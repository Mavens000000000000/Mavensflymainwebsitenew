/// Import & Posting: per service (visa, ticket, hotel, transport) a
/// sheet is imported, rows are allocated to a travel agent in bulk and
/// Accounts posts them to the agent's account. Built for the keyboard:
/// `/` search, Ctrl+A tick all shown, Ctrl+Enter post, Esc clear.
library;

import 'dart:ui' show PointerDeviceKind;

import 'widgets/admin_responsive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/format.dart';
import '../../data/models/cms_models.dart';
import '../../data/service_posting.dart';
import '../../data/visa_travel.dart';
import '../../data/traveller_lists.dart'
    show travellerFileTable, TravellerListFailure;
import 'transaction_panel.dart' show TransactionDialog;
import 'traveller_lists.dart' show travellerFilePickerProvider;
import 'posting_dialog.dart';
import 'travel_dates_editor.dart';
import 'widgets/profit_gate.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/missing_travel_dates_alert.dart';
import 'widgets/search_picker.dart';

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

class _StepCard extends StatelessWidget {
  const _StepCard(
      {super.key,
      required this.number,
      required this.name,
      required this.label,
      required this.selected,
      required this.attention,
      required this.onTap});
  final int number;
  final String name, label;
  final bool selected, attention;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : cc.textPrimary;
    return Material(
      color: selected ? cc.ink800 : cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: selected
                      ? cc.ink800
                      : (attention ? cc.error : cc.line))),
          child: Row(children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? Colors.white : cc.mist),
              child: Text('$number',
                  style: AppType.bodySmall(color: cc.ink800)
                      .copyWith(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: AppType.eyebrow(
                            color: selected ? Colors.white70 : cc.textTertiary)),
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: fg)
                            .copyWith(fontWeight: FontWeight.w600)),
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
  @override
  bool get wantKeepAlive => true;
  String _service = 'visa';
  String _view = 'unposted';
  PostingSummary? _summary;
  String _query = '';
  String _agentFilter = '';
  PostingBoard? _board;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  // Alert counts, fetched by themselves on load (owner, 21 Dec):
  // rows still Posted although taken off their invoice, and rows
  // that need a manual check. Nobody has to go looking or click.
  int _stuckCount = 0;
  int _manualCount = 0;
  final _picked = <String>{};
  final _search = FocusNode();
  final _agent = TextEditingController();
  String _agentId = '';

  ServicePostingApi get _api => ref.read(servicePostingApiProvider);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _load();
  }

  /// The screen's keys, wherever the focus is, while it is the page on
  /// top. Typing in a field keeps its own Ctrl+A and `/`.
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    final typing = FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>() !=
        null;
    final ctrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final k = e.logicalKey;
    if (ctrl && k == LogicalKeyboardKey.enter) {
      _post();
    } else if (ctrl && k == LogicalKeyboardKey.keyA && !typing) {
      _tickAllShown();
    } else if (k == LogicalKeyboardKey.slash && !typing && !ctrl) {
      _search.requestFocus();
    } else if (k == LogicalKeyboardKey.escape && _picked.isNotEmpty) {
      setState(_picked.clear);
    } else {
      return false;
    }
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _search.dispose();
    _agent.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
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
      if (!mounted) return;
      ref.invalidate(postingSummaryProvider);
      _summary = sum;
      setState(() {
        _board = b;
        _error = null;
        _loading = false;
        _picked.removeWhere((id) => !b.rows.any((r) => r.id == id));
      });
      if (b.canPost) {
        final askedService = _service;
        try {
          final found = await _api.stuckRows(askedService);
          // A slow answer for the service just left must not paint
          // its counts (or its hotel names) on this service's banner.
          if (mounted && _service == askedService) {
            setState(() {
              _stuckCount = found.stuck.length;
              _manualCount = found.manual.length;
            });
          }
        } on PostingFailure {
          // The banner simply stays away; the rows still show.
        }
      }
    } on PostingFailure catch (e) {
      if (!mounted) return;
      // A desk opened on a service that is not its own: go to its own.
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _say(String text, {bool good = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text),
        backgroundColor: good ? cc.success : null,
      ));

  Future<T?> _run<T>(Future<T> Function() work) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await work();
    } on PostingFailure catch (e) {
      if (mounted) _say(e.message);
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
            (_agentFilter.isEmpty || r.agentId == _agentFilter) &&
            (q.isEmpty ||
                r.fields.values.any((v) => '$v'.toLowerCase().contains(q)) ||
                r.agentName.toLowerCase().contains(q) ||
                r.invoice.toLowerCase().contains(q) ||
                r.postingRef.toLowerCase().contains(q) ||
                r.importedAt.startsWith(q)))
          r,
    ];
  }

  List<PostingRow> get _pickedRows => [
        for (final r in _board?.rows ?? const <PostingRow>[])
          if (_picked.contains(r.id)) r,
      ];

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

  Future<void> _template() async {
    final t = _board?.template ?? const [];
    if (t.length < 2) return;
    await exportSheet(
        _board!.ceoAmounts ? 'ticket-ceo-import-template.xlsx' : '$_service-import-template.xlsx',
        t[0], [t[1]], chooseColumns: false);
  }

  Future<void> _import() async {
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
        () => _api.import(_service, file.name, table, dryRun: true));
    if (preview == null || !mounted) return;
    final go = await showDialog<bool>(
        context: context,
        builder: (_) => _PreviewDialog(
            file: file.name,
            result: preview,
            // The template's columns first, then what the check always
            // showed; empty values are left out of each line anyway.
            fields: {...keyFields(_board!), ..._board!.fields.take(4)}
                .toList()));
    if (go != true || !mounted) return;
    final done = await _run(
        () => _api.import(_service, file.name, table, dryRun: false));
    if (done == null || !mounted) return;
    _say('${done.valid} imported, ${done.invalid} failed, '
        '${done.duplicates} already imported.');
    setState(() => _view = done.valid > 0 ? 'all' : 'failed');
    await _load(quiet: true);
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
              content: const Text('Nothing is deleted. The rows stay in '
                  'the Failed or rejected view and can never be posted.'),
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
    _say('${r.done} set aside as Rejected: kept in the Failed or '
        'rejected view, nothing deleted.');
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
              content: const Text('Nothing is deleted. The row stays in '
                  'the Failed or rejected view and can never be posted.'),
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
        ? 'Set aside as Rejected: kept in the Failed or rejected view, '
            'nothing deleted.'
        : 'Not set aside: the row is posted or already gone.');
    await _load(quiet: true);
  }

  Future<void> _post() async {
    if (_board?.canPost != true) return;
    final rows = [
      for (final r in _pickedRows)
        if (!r.posted) r,
    ];
    if (rows.isEmpty) return _say('Tick the rows to post first.');
    // Agent, rates and vendor costs are entered and checked here, and
    // the window sends them itself: a refusal loses nothing typed.
    final done = await showDialog<(PostingRequest, PostingOutcome?)>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PostToAccountDialog(
            board: _board!,
            rows: rows,
            post: (ask) => _api.post(ask.ids,
                agentId: ask.agentId,
                rates: ask.rates,
                costs: ask.costs,
                rateFx: ask.rateFx,
                costFx: ask.costFx,
                departure: ask.departure,
                returnDate: ask.returnDate,
                description: ask.description),
            showProfit: ref.read(profitVisibleProvider)));
    if (done == null || !mounted) return;
    final (ask, r!) = done;
    final held = rows.length - ask.ids.length + r.blocked.length;
    // The server lists nothing for a row it no longer has: the CEO
    // deleted it while the posting window was open (22 Dec).
    final posted = r.postings.fold<int>(0, (n, p) => n + p.rows);
    final gone = ask.ids.length -
        posted - r.already - r.blocked.length - r.failed.length;
    final nothing =
        r.postings.isEmpty && r.failed.isEmpty && r.blocked.isEmpty;
    final allGone = nothing && r.already == 0;
    _say([
      if (r.postings.isNotEmpty)
        'Posted: ${[
          for (final p in r.postings)
            '${p.rows} to ${p.agent} on ${p.invoice}',
        ].join('; ')}.',
      if (allGone)
        'Nothing was posted: these rows are no longer in the Posting Center.'
      else if (nothing && gone > 0)
        'Nothing new was posted: ${r.already} of these rows '
            '${r.already == 1 ? 'was' : 'were'} already posted.'
      else if (nothing)
        'Nothing new was posted: these rows were already posted.',
      if (gone > 0 && !allGone)
        '$gone ${gone == 1 ? 'row is' : 'rows are'} no longer in the Posting '
            'Center: nothing was posted for ${gone == 1 ? 'it' : 'them'}.',
      if (held > 0)
        '$held held back and still unposted'
            '${r.blocked.isEmpty ? '' : ' (${r.blocked.first.name}: ${r.blocked.first.reason})'}.',
      if (r.failed.isNotEmpty)
        '${r.failed.length} failed and stay unposted: ${r.failed.first}',
    ].join(' '));
    setState(() {
      _picked.clear();
      // Stay on what is still unposted; show the posted when none is.
      if (held == 0 && r.failed.isEmpty && posted + r.already > 0) {
        _view = 'posted';
      }
    });
    await _load(quiet: true);
  }

  Future<void> _reverse(PostingRow row) async {
    final b = _board!;
    final same = [
      for (final r in b.rows)
        if (r.invoice == row.invoice) r,
    ];
    final total = same.fold<num>(0, (a, r) => a + r.salePkr);
    final reason = TextEditingController();
    final why = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('Reverse posting ${row.invoice}?'),
              content: SingleChildScrollView(child: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${same.length} row${same.length == 1 ? '' : 's'}, '
                        '${moneyPkr(total)}, ${row.agentName}. The invoice '
                        'is cancelled, its sale leaves the agent\'s '
                        'account, and the rows go back to Allocated so '
                        'they can be corrected and posted again. Nothing '
                        'is deleted.',
                        key: const ValueKey('posting-reverse-summary')),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('posting-reverse-reason'),
                      controller: reason,
                      autofocus: true,
                      decoration: const InputDecoration(
                          isDense: true, labelText: 'Reason *'),
                      onSubmitted: (v) => v.trim().length >= 4
                          ? Navigator.pop(context, v.trim())
                          : null,
                    ),
                  ],
                ),
              )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('posting-reverse-confirm'),
                    onPressed: () => reason.text.trim().length >= 4
                        ? Navigator.pop(context, reason.text.trim())
                        : null,
                    child: const Text('Reverse posting')),
              ],
            ));
    if (why == null || !mounted) return;
    final n = await _run(() => _api.reverse(row.invoice, why));
    if (n == null || !mounted) return;
    _say('Reversed ${row.invoice}: $n row${n == 1 ? '' : 's'} back to '
        'Allocated.');
    setState(() => _view = 'allocated');
    await _load(quiet: true);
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
                    subtitle: Text(
                        '${(DateTime.tryParse(r.at)?.toLocal().toString() ?? r.at).split('.').first} '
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

  /// One-time reconcile (owner, 21 Dec): posted rows whose line was
  /// taken off their invoice before invoice sync existed still show
  /// the old agent here. Preview first — traveller, old agent,
  /// amount, invoice — and only the approved list goes back to
  /// Unposted. Rows that cannot be identified for certain are shown
  /// apart, to check manually; they are never changed by this.
  Future<void> _stuckRows() async {
    final found = await _run(() => _api.stuckRows(_service));
    if (found == null || !mounted) return;
    if (found.stuck.isEmpty && found.manual.isEmpty) {
      _say('No stuck rows: every posted row is still on its invoice.');
      return;
    }
    await showDialog<void>(
        context: context,
        builder: (_) => _ManualCheckDialog(
              serviceLabel: kPostingServices[_service] ?? _service,
              stuck: found.stuck,
              manual: found.manual,
              board: _board!,
              api: _api,
              travelApi: ref.read(visaTravelApiProvider),
            ));
    if (mounted) await _load(quiet: true);
  }

  Future<void> _edit(PostingRow row) async {
    final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _EditDialog(
            row: row, fields: _board!.fields, api: _api));
    // Refused too: the server keeps what was typed on the row.
    if (saved != null && mounted) await _load(quiet: true);
  }

  /// View: the whole entry in one popup, with Edit inside it. A posted
  /// entry is edited there too — account, rate, details, vendor cost —
  /// and the invoice and ledger move with it (owner, 21 Dec).
  /// See Unposted (owner, 22 Dec): the returned rows themselves in
  /// one popup, not a squeezed list far below the banner where
  /// nothing seemed to come up. A row click opens its card.
  Future<void> _returnedRows(List<PostingRow> rows) async {
    await showDialog<void>(
        context: context,
        builder: (_) => _ReturnedDialog(
              serviceLabel: kPostingServices[_service] ?? _service,
              board: _board!,
              api: _api,
              travelApi: ref.read(visaTravelApiProvider),
              refresh: () async {
                await _load(quiet: true);
                return _board;
              },
            ));
    if (mounted) await _load(quiet: true);
  }

  /// The red banner's list (owner, 22 Dec): one big popup screen with
  /// every posted visa that has no travelling dates, roomy and
  /// searchable — not squeezed under the banner. A row click opens
  /// that traveller's card, where Edit adds the dates.
  Future<void> _missingDates() async {
    await showDialog<void>(
        context: context,
        builder: (_) => _MissingDatesDialog(
              board: _board!,
              api: _api,
              travelApi: ref.read(visaTravelApiProvider),
              refresh: () async {
                await _load(quiet: true);
                return _board;
              },
            ));
    if (mounted) await _load(quiet: true);
  }

  Future<void> _viewRow(PostingRow row) async {
    final done = await showDialog<String>(
        context: context,
        builder: (_) => _EntryDialog(
            row: row,
            board: _board!,
            api: _api,
            travelApi: ref.read(visaTravelApiProvider)));
    if (done == null || !mounted) return;
    _say(done,
        good: done.startsWith('Saved') || done.startsWith('Moved'));
    await _load(quiet: true);
  }

  /// View More (owner, 22 Dec): a whole new page, travellers full
  /// screen and clear, scroll as well. Select travellers there and
  /// the adjust buttons stand on top — choose the agent/customer
  /// account, Allocate, Post to account, Add costing (the posting
  /// dialog's vendor + cost) — the same structure as below.
  Future<void> _viewMore(PostingBoard board) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        child: StatefulBuilder(builder: (context, setLocal) {
          final b = _board ?? board;
          final shown = _shown;
          final picked = _pickedRows;
          final pickedTotal = picked.fold<num>(0, (a, r) => a + r.salePkr);
          void refresh() {
            if (mounted) setState(() {});
            setLocal(() {});
          }

          return Scaffold(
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
                          initialValue: _query,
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
                          onChanged: (v) {
                            _query = v;
                            refresh();
                          },
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                            color: cc.mist,
                            borderRadius:
                                BorderRadius.circular(AppRadius.sm)),
                        child: Text(
                            '${picked.length} selected · '
                            '${moneyPkr(pickedTotal)}',
                            key: const ValueKey('posting-full-picked'),
                            style: AppType.body()
                                .copyWith(fontWeight: FontWeight.w600)),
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
                                  // Add costing: the posting dialog
                                  // carries vendor + cost per row.
                                  await _post();
                                  refresh();
                                },
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: const Text('Add costing'),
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
                      OutlinedButton.icon(
                        key: const ValueKey('posting-full-print'),
                        onPressed: shown.isEmpty ? null : () async {
                          final scope = picked.isNotEmpty ? picked : shown;
                          final t = postingExportTable(b, scope);
                          await exportPdf(
                            'Travellers — ${kPostingServices[_service] ?? _service}',
                            t.headers, t.rows,
                            note: picked.isNotEmpty
                                ? '${scope.length} selected rows'
                                : '${scope.length} rows shown (filtered view)');
                        },
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: Text(picked.isNotEmpty
                            ? 'Print selected (${picked.length})'
                            : 'Print (${shown.length})'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('posting-full-excel'),
                        onPressed: shown.isEmpty ? null : () async {
                          final scope = picked.isNotEmpty ? picked : shown;
                          final t = postingExportTable(b, scope);
                          await exportSheet(
                            'travellers-$_service-${picked.isNotEmpty ? 'selected' : 'shown'}.xlsx',
                            t.headers, t.rows,
                            title: 'Travellers — ${kPostingServices[_service] ?? _service} · '
                                '${scope.length} ${picked.isNotEmpty ? 'selected' : 'shown'} rows');
                        },
                        icon: const Icon(Icons.table_view_outlined, size: 18),
                        label: Text(picked.isNotEmpty
                            ? 'Export Excel — selected (${picked.length})'
                            : 'Export Excel (${shown.length})'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Expanded(
                    child: shown.isEmpty
                        ? const Center(child: Text('No rows in this view.'))
                        : _Table(
                            board: b,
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
                            onReverse: b.canPost
                                ? (r) async {
                                    await _reverse(r);
                                    refresh();
                                  }
                                : null,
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
        }),
      ),
    );
    if (mounted) setState(() {});
  }

  /// By its number first: an invoice made in Invoices & Receipts has a
  /// document name of its own.
  Future<void> _payments(PostingRow row) async {
    final all = FirebaseFirestore.instance.collection('invoices');
    final DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      final byNumber =
          await all.where('number', isEqualTo: row.invoice).limit(1).get();
      snap = byNumber.docs.firstOrNull ?? await all.doc(row.invoice).get();
    } catch (e) {
      if (!mounted) return;
      return _say('$e'.contains('permission-denied')
          ? 'Your login may not open invoice ${row.invoice}. Ask Accounts.'
          : 'Invoice ${row.invoice} could not be read. Check your '
              'connection and try again.');
    }
    if (!mounted) return;
    if (!snap.exists) return _say('Invoice ${row.invoice} was not found.');
    await showDialog<void>(
        context: context,
        builder: (_) => TransactionDialog(
            invoice: InvoiceDoc.fromMap(snap.id, snap.data()!)));
    await _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final b = _board;
    final services = b?.services ?? kPostingServices.keys.toList();
    return SizedBox(
      child: SizedBox(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: TablePageColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.embedded)
                SectionToolbar(
                  title: 'Unposted Entries Center',
                  subtitle: widget.mayPost
                      ? 'Import the basic sheet, complete each entry '
                          'here, then post it to the agent\'s account with its '
                          'rate. An entry stays here until its posting succeeds.'
                      : 'Import the basic sheet and complete each entry here. '
                          'Accounts posts it to the agent\'s account with its '
                          'rate; an entry stays here until then.',
                  actions: [
                    if (Navigator.of(context).canPop())
                      IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close)),
                  ],
                ),
              Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                Text('SERVICE',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                for (final s in services)
                  ChoiceChip(
                    key: ValueKey('posting-service-$s'),
                    label: Text('${kPostingServices[s]}'),
                    selected: _service == s,
                    onSelected: (_) {
                      setState(() {
                        _service = s;
                        _picked.clear();
                        _view = 'all';
                      });
                      _load();
                    },
                  ),
              ]),
              const SizedBox(height: AppSpace.sm),
              if (_loading)
                const Expanded(
                    child: Center(child: CircularProgressIndicator()))
              else if (b == null)
                Expanded(
                    child: Center(
                        child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error ?? 'Could not load.',
                        key: const ValueKey('posting-error')),
                    const SizedBox(height: 8),
                    OutlinedButton(
                        onPressed: _load, child: const Text('Try again')),
                  ],
                )))
              else
                Expanded(child: _body(b)),
            ],
          ),
        ),
      ),
    );
  }

  /// The step's own action is the filled one; the rest stay to hand.
  Widget _stepButton(
          {required Key key,
          required bool primary,
          required VoidCallback? onPressed,
          required IconData icon,
          required String label}) =>
      primary
          ? FilledButton.icon(
              key: key,
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44)),
              icon: Icon(icon, size: 18),
              label: Text(label))
          : OutlinedButton.icon(
              key: key,
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44)),
              icon: Icon(icon, size: 18),
              label: Text(label));

  Widget _body(PostingBoard b) {
    final shown = _shown;
    final picked = _pickedRows;
    final pickedTotal = picked.fold<num>(0, (a, r) => a + r.salePkr);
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
                    'Next: allocate ${count('unallocated')} rows')
                : count('ready') > 0
                    ? (
                        'ready',
                        b.canPost
                            ? 'Next: post ${count('ready')} ready'
                            : '${count('ready')} ready for Accounts'
                      )
                    : ('posted', 'All done: see posted');
    // Rows an invoice/agent removal already brought back Unposted
    // by itself — shown at once, so nobody has to go looking.
    final returnedRows = b.rows
        .where((r) =>
            !r.posted &&
            r.reversals.any((x) => x.reason.contains('back to Unposted')))
        .toList();
    final returned = returnedRows.length;
    final serviceLabel = kPostingServices[_service] ?? _service;
    // Posted visas with no travelling dates: tracking cannot count
    // them, so they are named here at once, not left to be found.
    final missingDates = _service == 'visa'
        ? b.rows.where((r) => r.posted && r.missingTravelDates).length
        : 0;
    final head = <Widget>[
        // Big red alert with the count (owner, 21 Dec): a posted visa
        // without travelling dates cannot be tracked, so it shouts.
        if (missingDates > 0) ...[
          MissingTravelDatesBanner(
            key: const ValueKey('posting-missing-dates-alert'),
            compact: true,
            count: missingDates,
            // Edit of a posted row only where there is one.
            message: 'posted visa${missingDates == 1 ? '' : 's'} '
                '${missingDates == 1 ? 'has' : 'have'} NO TRAVEL DATES'
                '${b.canPost ? ' — click a traveller and add the dates in '
                    'Edit' : ''}.',
            actionLabel: 'See Posted',
            onAction: _missingDates,
          ),
          const SizedBox(height: AppSpace.sm),
        ],
        if (returned > 0 || _stuckCount > 0 || _manualCount > 0) ...[
          Container(
            key: const ValueKey('posting-sync-alert'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cc.mist,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: cc.warning),
            ),
            child: Row(children: [
              Icon(Icons.notifications_active_outlined,
                  size: 20, color: cc.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  [
                    if (returned > 0)
                      '$returned $serviceLabel '
                          'row${returned == 1 ? '' : 's'} taken off '
                          'an invoice or agent account came back Unposted '
                          'by itself — ready to post to the right account.',
                    if (_stuckCount > 0)
                      '$_stuckCount old $serviceLabel '
                          'row${_stuckCount == 1 ? '' : 's'} '
                          'still show Posted although taken off the '
                          'invoice (from before automatic sync).',
                    if (_manualCount > 0)
                      '$_manualCount $serviceLabel '
                          'row${_manualCount == 1 ? '' : 's'} '
                          'need a manual check — nothing is changed '
                          'for them until a person checks.',
                  ].join(' '),
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (returned > 0)
                TextButton(
                  key: const ValueKey('posting-sync-alert-view'),
                  onPressed: () => _returnedRows(returnedRows),
                  child: const Text('See Unposted'),
                ),
              if (_stuckCount > 0 || _manualCount > 0)
                TextButton(
                  key: const ValueKey('posting-sync-alert-check'),
                  onPressed: _busy ? null : _stuckRows,
                  child: const Text('Review'),
                ),
            ]),
          ),
          const SizedBox(height: AppSpace.sm),
        ],
        if (_summary != null) ...[
          UnpostedCounters(
              compact: true,
              summary: _summary!,
              selected: _service,
              onOpen: (s) {
                setState(() {
                  _service = s;
                  _view = 'unposted';
                  _picked.clear();
                });
                _load();
              }),
          const SizedBox(height: AppSpace.sm),
        ],
        // Search first and big (owner, 22 Dec): find a traveller by
        // name at once; import, allocate and move stay in view below.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 520,
              child: TextField(
                key: const ValueKey('posting-search'),
                focusNode: _search,
                decoration: InputDecoration(
                    filled: true,
                    prefixIcon: const Icon(Icons.search, size: 24),
                    hintText:
                        'Search traveller name, passport, type, date  ( / )',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16)),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            SizedBox(
              width: 320,
              child: SearchPickerField(
                key: const ValueKey('posting-agent-filter'),
                label: 'Show account',
                hint: 'All accounts',
                icon: Icons.business_outlined,
                value: _agentFilter,
                noneLabel: 'All accounts',
                options: [
                  for (final a in b.agents)
                    PickOption(a.id, a.name,
                        subtitle: a.code, tag: 'Travel agent'),
                  for (final a in b.customers)
                    PickOption(a.id, a.name,
                        subtitle: a.code, tag: 'Customer'),
                ],
                onChanged: (v) => setState(() => _agentFilter = v),
              ),
            ),
            Tooltip(
              message: '/ search · Ctrl+A tick all shown · '
                  '${b.canPost ? 'Ctrl+Enter post · ' : ''}'
                  'Esc clear ticks. Click a row to tick it; the pencil '
                  'corrects it.',
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.keyboard_outlined,
                    size: 16, color: cc.textTertiary),
                const SizedBox(width: 4),
                Text('Shortcuts',
                    style: AppType.bodySmall(color: cc.textTertiary)),
              ]),
            ),
          ],
        ),
        // The work, in the order it is done. A step is a view of the
        // rows plus the one thing to do with them.
        LayoutBuilder(builder: (context, box) {
          final cards = [
            for (var n = 0; n < _steps.length; n++)
              _StepCard(
                key: ValueKey('posting-view-${_steps[n].view}'),
                number: n + 1,
                name: _steps[n].name,
                label: '${_views[_steps[n].view]} ${count(_steps[n].view)}',
                selected: _view == _steps[n].view,
                attention: _steps[n].view == 'failed' && toFix > 0,
                onTap: () => setState(() => _view = _steps[n].view),
              ),
          ];
          return box.maxWidth >= 900
              ? Row(children: [
                  for (var n = 0; n < cards.length; n++) ...[
                    if (n > 0)
                      Icon(Icons.chevron_right,
                          size: 18, color: cc.textTertiary),
                    Expanded(child: cards[n]),
                  ],
                ])
              : Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final c in cards) SizedBox(width: 200, child: c),
                ]);
        }),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('MORE VIEWS', style: AppType.eyebrow(color: cc.textTertiary)),
            for (final v in _views.entries)
              if (!_steps.any((st) => st.view == v.key))
                FilterChip(
                  key: ValueKey('posting-view-${v.key}'),
                  visualDensity: VisualDensity.compact,
                  label: Text('${v.value} ${count(v.key)}'),
                  selected: _view == v.key,
                  onSelected: (_) => setState(() => _view = v.key),
                ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpace.smd),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(step?.title ?? _views[_view] ?? '',
                          key: const ValueKey('posting-step-title'),
                          style: AppType.h3(color: cc.textPrimary)),
                      const SizedBox(height: 2),
                      Text(
                          switch (step?.view) {
                            null => 'Tick rows, then allocate or post them.',
                            'posted' when !b.canPost =>
                              'Posted rows with their invoice and payment '
                                  'status. Click a row to view it whole.',
                            'ready' when !b.canPost =>
                              'These rows have an account and a rate. '
                                  'Accounts posts them.',
                            _ => step!.help,
                          },
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    ],
                  ),
                ),
                if (_busy)
                  const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                if (nextView != _view)
                  Flexible(
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('posting-next-step'),
                      onPressed: () => setState(() => _view = nextView),
                      icon: const Icon(Icons.arrow_forward, size: 16),
                      label: Text(nextLabel,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
              ]),
              const SizedBox(height: AppSpace.smd),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                        color: cc.mist,
                        borderRadius: BorderRadius.circular(AppRadius.sm)),
                    child: Text(
                        '${picked.length} ticked · ${moneyPkr(pickedTotal)}',
                        key: const ValueKey('posting-picked'),
                        style: AppType.body()
                            .copyWith(fontWeight: FontWeight.w600)),
                  ),
                  if (b.canImport) ...[
                    OutlinedButton.icon(
                      key: const ValueKey('posting-template'),
                      onPressed: _template,
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44)),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Template'),
                    ),
                    _stepButton(
                      key: const ValueKey('posting-import'),
                      primary: _view == 'all' || b.rows.isEmpty,
                      onPressed: _busy ? null : _import,
                      icon: Icons.upload_file_outlined,
                      label: 'Import Excel or CSV',
                    ),
                    SizedBox(
                      width: 260,
                      child: SearchPickerField(
                        key: const ValueKey('posting-agent'),
                        label: 'Agent or customer',
                        hint: 'Choose an account',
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
                        onChanged: (v) => setState(() {
                          _agentId = v;
                          _agent.text = [
                            for (final a in [...b.agents, ...b.customers])
                              if (a.id == v) a.name,
                          ].firstOrNull ?? '';
                        }),
                      ),
                    ),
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
                      style: TextButton.styleFrom(
                          minimumSize: const Size(0, 44)),
                      child: const Text('Set aside'),
                    ),
                  ],
                  if (b.canDelete)
                    TextButton.icon(
                      key: const ValueKey('posting-delete-picked'),
                      onPressed: _busy ? null : _deleteRows,
                      style: TextButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          foregroundColor:
                              Theme.of(context).colorScheme.error),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Delete'),
                    ),
                  if (b.canPost)
                    _stepButton(
                      key: const ValueKey('posting-post'),
                      primary: _view != 'all' && _view != 'unallocated',
                      onPressed: _busy ? null : _post,
                      icon: Icons.point_of_sale_outlined,
                      label: 'Post to account',
                    )
                  else
                    Text('Accounts posts allocated rows.',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                ],
              ),
            ],
          ),
        ),
      ];
    final table = shown.isEmpty
              ? Center(
                  child: Text(
                      b.rows.isEmpty
                          ? 'Nothing imported yet. Download the template, '
                              'fill it, then press Import Excel or CSV.'
                          : 'No rows in this view.',
                      key: const ValueKey('posting-empty')))
              : _Table(
                  board: b,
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
                  deleteIsReal: b.canDelete,
                  onDelete: b.canDelete
                      ? _deleteRow
                      : (b.canImport ? _rejectRow : null),
                );
    final foot = <Widget>[
        // View More (owner, 22 Dec): the travellers also open on a
        // whole new full-screen page where they stand clear, with
        // the adjust buttons on top. Scrolling here stays as it is.
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            key: const ValueKey('posting-view-more'),
            onPressed: () => _viewMore(b),
            icon: const Icon(Icons.open_in_full, size: 18),
            label: Text('View More — all ${shown.length} '
                'traveller${shown.length == 1 ? '' : 's'} full screen'),
          ),
        ),
        if (b.canPost)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('posting-stuck-rows'),
              onPressed: _busy ? null : _stuckRows,
              icon: const Icon(Icons.fact_check_outlined, size: 16),
              label: const Text('Check stuck rows'),
            ),
          ),
        if (b.reversals.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('posting-reversals'),
              onPressed: _reversalHistory,
              child: Text('${b.reversals.length} reversed posting'
                  '${b.reversals.length == 1 ? '' : 's'}: who, when and why'),
            ),
          ),
        if (b.batches.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                'Last import: ${b.batches.first.source.isEmpty ? 'file' : b.batches.first.source}, '
                '${b.batches.first.at.length >= 10 ? b.batches.first.at.substring(0, 10) : ''} by ${b.batches.first.by}: '
                '${b.batches.first.valid} valid, ${b.batches.first.invalid} failed, '
                '${b.batches.first.duplicates} already imported. '
                '${b.batches.length} import${b.batches.length == 1 ? '' : 's'} in the history.',
                key: const ValueKey('posting-history'),
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
      ];
    // On a phone the counters, steps, views, search and actions are
    // taller than the screen: pinned, they overflowed and the rows
    // had no room at all. There the whole page scrolls and the rows
    // get a fixed window; on wider screens the header stays pinned
    // and the rows take what is left, as before.
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 900 || box.maxHeight < 640) {
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...head,
              const SizedBox(height: AppSpace.sm),
              SizedBox(height: 520, child: table),
              ...foot,
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...head,
          const SizedBox(height: AppSpace.sm),
          Expanded(child: table),
          ...foot,
        ],
      );
    });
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


/// Print / Excel table for the full-screen travellers page (owner,
/// 26 Dec): print the data and work on it by hand, or take it into
/// Excel. CEO amounts (fare, taxes, cost, refunds, margin) appear
/// only for the CEO login — staff exports never carry them, even if
/// a row somehow holds them.
@visibleForTesting
({List<String> headers, List<List<String>> rows}) postingExportTable(
    PostingBoard board, List<PostingRow> rows) {
  const ceoKeys = {'farePkr','taxesPkr','costPkr','airlineRefundPkr','refundToCustomerPkr'};
  final fields = [
    for (final f in keyFields(board))
      // The CEO block below carries Vendor once (cost vendor, falling
      // back to the sheet vendor); the sheet field beside it printed
      // the same vendor twice and squeezed the paper (26 Dec).
      if (!ceoKeys.contains(f.key) &&
          f.key != 'salePkr' &&
          !(board.ceoAmounts && f.key == 'vendor'))
        f,
  ];
  String amt(num v) => v == 0 ? '' : '${v.round()}';
  final headers = <String>[
    'Row',
    for (final f in fields) f.label == 'Status' ? 'Entry status' : f.label,
    'Agent / customer',
    if (board.ceoAmounts) ...[
      'Fare (PKR)','Taxes (PKR)','Cost (PKR)','Selling (PKR)','Margin (PKR)',
      'Refund from airline (PKR)','Refund to customer (PKR)','Vendor',
    ] else
      'Sale (PKR)',
    'Reason for not posting','Posting status','Invoice','Posting reference',
    'Manual notes',
  ];
  return (
    headers: headers,
    rows: [
      for (final r in rows)
        [
          '${r.line}',
          for (final f in fields) r.text(f.key),
          r.agentName,
          if (board.ceoAmounts) ...[
            amt(r.farePkr), amt(r.taxesPkr),
            amt(r.importedCostPkr > 0 ? r.importedCostPkr : r.costPkr),
            amt(r.salePkr),
            (r.salePkr > 0 && (r.importedCostPkr > 0 || r.costPkr > 0))
                ? amt(r.salePkr - (r.importedCostPkr > 0 ? r.importedCostPkr : r.costPkr))
                : '',
            amt(r.airlineRefundPkr), amt(r.refundToCustomerPkr),
            r.costVendor.isNotEmpty ? r.costVendor : r.text('vendor'),
          ] else
            amt(r.salePkr),
          r.posted ? '' : r.reasons.join(', '),
          [r.allocation, r.posting, r.payment].where((x)=>x.isNotEmpty).join(' · '),
          r.invoice, r.postingRef, '',
        ],
    ],
  );
}

class _Table extends StatelessWidget {
  const _Table({
    required this.board,
    required this.rows,
    required this.picked,
    required this.onTick,
    required this.onTickAll,
    required this.onEdit,
    required this.onView,
    required this.onPayments,
    required this.onReverse,
    required this.onDelete,
    this.deleteIsReal = false,
  });

  /// True when [onDelete] removes the row for good (the CEO); false
  /// when it only sets the row aside as Rejected, so the icon and its
  /// words say which (owner, 22 Dec: delete looked like delete but
  /// only set aside).
  final bool deleteIsReal;

  final PostingBoard board;
  final List<PostingRow> rows;
  final Set<String> picked;
  final void Function(PostingRow) onTick;
  final VoidCallback onTickAll;
  final void Function(PostingRow)? onEdit;
  final void Function(PostingRow) onView;
  final void Function(PostingRow) onPayments;
  final void Function(PostingRow)? onReverse;
  final void Function(PostingRow)? onDelete;

  @override
  Widget build(BuildContext context) {
    final cols = keyFields(board).take(5).toList();
    // The table fits the screen it is on (owner, 22 Dec: View More
    // was stuck, spaces everywhere, not the whole screen). Columns
    // keep their full widths on a wide screen, share out extra room
    // to Status/Reason, and shrink together on a narrow one down to
    // readable minimums — only below those does it scroll sideways,
    // and then a mouse drag swipes it too, not just the wheel.
    return LayoutBuilder(builder: (context, box) {
      final avail = box.maxWidth.isFinite ? box.maxWidth : 1600.0;
      // tick, row, fields…, agent, sale, reason, status, ref, actions
      final base = <double>[
        44, 48, for (final _ in cols) 150, 160, 100, 260, 400, 180, 144,
      ];
      final mins = <double>[
        44, 36, for (final _ in cols) 92, 96, 76, 120, 170, 104, 108,
      ];
      final total = base.fold(0.0, (a, b) => a + b) + 5;
      final w = [...base];
      if (avail >= total) {
        final extra = avail - total;
        w[w.length - 3] += extra * 0.6; // Status
        w[w.length - 4] += extra * 0.4; // Reason
      } else {
        final scale = avail / total;
        for (var i = 0; i < w.length; i++) {
          w[i] = (base[i] * scale).clamp(mins[i], base[i]);
        }
        // Still wider than the screen: take the rest off the widest
        // flexible columns, never below their minimums.
        var over = w.fold(0.0, (a, b) => a + b) + 5 - avail;
        while (over > 0.5) {
          var widest = -1;
          var room = 0.0;
          for (var i = 2; i < w.length; i++) {
            if (w[i] - mins[i] > room) {
              room = w[i] - mins[i];
              widest = i;
            }
          }
          if (widest < 0) break;
          final cut = over < room ? over : room;
          w[widest] -= cut;
          over -= cut;
        }
      }
      final wTick = w[0], wRow = w[1];
      final wField = cols.isEmpty ? 150.0 : w[2];
      final wAgent = w[2 + cols.length];
      final wSale = w[3 + cols.length];
      final wReason = w[4 + cols.length];
      final wStatus = w[5 + cols.length];
      final wRef = w[6 + cols.length];
      final wActions = w[7 + cols.length];
      final width = w.fold(0.0, (a, b) => a + b) + 5;
    Widget cell(double w, Widget child, {bool right = false}) => SizedBox(
        width: w,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Align(
              alignment:
                  right ? Alignment.centerRight : Alignment.centerLeft,
              child: child),
        ));
    Widget txt(String s, {bool head = false}) => Text(s,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: head
            ? AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontWeight: FontWeight.w700)
            : AppType.bodySmall(color: cc.textPrimary));
    // Every unposted row on show can be ticked, failed and rejected
    // ones too, so the top tick is never dead in the Failed view and
    // marks all (owner, 22 Dec); same rule as _tickAllShown.
    final open = rows.where((r) => !r.posted).toList();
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
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          child: Column(children: [
            Container(
              height: 40,
              decoration: BoxDecoration(
                  color: cc.mist,
                  border: Border(bottom: BorderSide(color: cc.lineStrong))),
              child: Row(children: [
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
                for (final f in cols) cell(wField, txt(f.label, head: true)),
                cell(wAgent, txt('Agent', head: true)),
                cell(wSale, txt('Sale (PKR)', head: true), right: true),
                cell(wReason, txt('Reason for not posting', head: true)),
                cell(wStatus, txt('Status', head: true)),
                cell(wRef, txt('Posting reference', head: true)),
                SizedBox(width: wActions),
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
                  return InkWell(
                    key: ValueKey('posting-row-${r.id}'),
                    onTap: r.posted ? () => onView(r) : () => onTick(r),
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
                        for (final f in cols)
                          cell(wField, txt(r.text(f.key))),
                        cell(wAgent, txt(r.agentName.isEmpty ? '—' : r.agentName)),
                        cell(wSale,
                            txt(r.salePkr > 0 ? money(r.salePkr) : '—'),
                            right: true),
                        cell(
                            wReason,
                            r.posted
                                ? const SizedBox.shrink()
                                : Tooltip(
                                    message: [
                                      ...r.reasons,
                                      if (r.missing.isNotEmpty)
                                        'To fill in later: '
                                            '${r.missing.join(', ')}',
                                      if (r.postError.isNotEmpty) r.postError,
                                      ...r.errors,
                                    ].join('\n'),
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(children: [
                                        if (r.postError.isNotEmpty) ...[
                                          postingBadge('Posting failed'),
                                          const SizedBox(width: 4),
                                        ],
                                        if (r.reasons.isEmpty) ...[
                                          postingBadge('Ready for posting'),
                                          const SizedBox(width: 4),
                                        ],
                                        for (final x in r.reasons) ...[
                                          postingBadge(x),
                                          const SizedBox(width: 4),
                                        ],
                                        if (r.missing.isNotEmpty)
                                          StatusChip.followUp(
                                              'To fill in later: '
                                              '${r.missing.join(', ')}'),
                                      ]),
                                    ))),
                        cell(
                            wStatus,
                            r.failed
                                ? Row(children: [
                                    postingBadge(r.importStatus),
                                    const SizedBox(width: 6),
                                    Expanded(
                                        child: Tooltip(
                                            message: r.errors.join('\n'),
                                            child: txt(r.errors.join(' ')))),
                                  ])
                                : SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(children: [
                                      // Posted says allocated already;
                                      // the agent is in its own column.
                                      if (!r.posted) ...[
                                        postingBadge(r.allocation),
                                        const SizedBox(width: 6),
                                      ],
                                      postingBadge(r.posting),
                                      if (noDates) ...[
                                        const SizedBox(width: 6),
                                        MissingTravelDatesBadge(
                                            key: ValueKey(
                                                'posting-no-dates-${r.id}'),
                                            incomplete:
                                                r.travelDatesIncomplete),
                                      ],
                                      if (!r.posted &&
                                          r.reversals.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Tooltip(
                                          message: [
                                            for (final x in r.reversals)
                                              '${x.invoice} reversed by ${x.by}: ${x.reason}',
                                          ].join('\n'),
                                          child: StatusChip.sent('Reversed'),
                                        ),
                                      ],
                                      if (r.payment.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        postingBadge(r.payment),
                                      ],
                                    ]),
                                  )),
                        cell(
                            wRef,
                            r.posted
                                ? Tooltip(
                                    message: 'Posted ${r.postedAt.length >= 10 ? r.postedAt.substring(0, 10) : ''} '
                                        'by ${r.postedBy} (${r.postingRef}). '
                                        'Paid ${moneyPkr(r.paidPkr)}.',
                                    child: txt(r.invoice))
                                : txt('—')),
                        SizedBox(
                          width: wActions,
                          child: Row(children: [
                            IconButton(
                                style: IconButton.styleFrom(minimumSize: const Size(36, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                padding: EdgeInsets.zero,
                                key: ValueKey('posting-view-${r.id}'),
                                tooltip: 'View entry',
                                icon: const Icon(Icons.visibility_outlined,
                                    size: 18),
                                onPressed: () => onView(r)),
                            if (r.posted) ...[
                              IconButton(
                                style: IconButton.styleFrom(minimumSize: const Size(36, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                padding: EdgeInsets.zero,
                                  key: ValueKey('posting-pay-${r.id}'),
                                  tooltip: 'Payments on ${r.invoice}',
                                  icon: const Icon(Icons.payments_outlined,
                                      size: 18),
                                  onPressed: () => onPayments(r)),
                              if (onReverse != null && r.paidPkr == 0)
                                IconButton(
                                style: IconButton.styleFrom(minimumSize: const Size(36, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                padding: EdgeInsets.zero,
                                    key: ValueKey(
                                        'posting-reverse-${r.id}'),
                                    tooltip:
                                        'Reverse posting ${r.invoice}',
                                    icon:
                                        const Icon(Icons.undo, size: 18),
                                    onPressed: () => onReverse!(r)),
                            ] else ...[
                              if (onEdit != null)
                                IconButton(
                                style: IconButton.styleFrom(minimumSize: const Size(36, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                padding: EdgeInsets.zero,
                                    key: ValueKey('posting-edit-${r.id}'),
                                    tooltip: 'Edit this row',
                                    icon: const Icon(Icons.edit_outlined,
                                        size: 18),
                                    onPressed: () => onEdit!(r)),
                              if (onDelete != null)
                                IconButton(
                                style: IconButton.styleFrom(minimumSize: const Size(36, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                padding: EdgeInsets.zero,
                                    key: ValueKey('posting-delete-${r.id}'),
                                    tooltip: deleteIsReal
                                        ? 'Delete this row'
                                        : 'Set aside as Rejected '
                                            '(nothing is deleted)',
                                    icon: Icon(
                                        deleteIsReal
                                            ? Icons.delete_outline
                                            : Icons.block,
                                        size: 18,
                                        color: deleteIsReal
                                            ? Theme.of(context)
                                                .colorScheme
                                                .error
                                            : null),
                                    onPressed: () => onDelete!(r)),
                            ],
                          ]),
                        ),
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

/// View one entry whole, and edit it in the same popup. Posted entries
/// are editable by Accounts staff, the Accounts Manager and the CEO
/// (board.canPost): account, selling rate, every detail and the vendor
/// cost; the server moves the invoice, sale voucher and vendor bill
/// with the entry, and keeps the correction in its history. Everyone
/// else sees the detail only.
class _EntryDialog extends StatefulWidget {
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
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  bool _editing = false;
  bool _saving = false;
  String _error = '';
  late String _agentId = widget.row.agentId;
  late String _vendorId = widget.row.costVendorId;
  late final _c = {
    for (final f in widget.board.fields)
      if (f.key != 'agent')
        f.key: TextEditingController(
            text: f.key == 'salePkr' && widget.row.salePkr == 0
                ? ''
                : widget.row.text(f.key)),
  };
  late final _cost = TextEditingController(
      text: widget.row.costPkr > 0 ? '${widget.row.costPkr}' : '');
  final _reason = TextEditingController();
  // Travelling dates as tracking reads them, picked in Edit (owner,
  // 22 Dec: the Edit had no way to add them).
  late String _departure = widget.row.travelDeparture.isNotEmpty
      ? widget.row.travelDeparture
      : widget.row.text('travelDate');
  late String _return = widget.row.travelReturn.isNotEmpty
      ? widget.row.travelReturn
      : widget.row.text('returnDate');

  PostingRow get r => widget.row;
  bool get _canEdit => r.posted ? widget.board.canPost : widget.board.canImport;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _cost.dispose();
    _reason.dispose();
    super.dispose();
  }

  String _when(String at) => at.length >= 16
      ? '${at.substring(0, 10)} ${at.substring(11, 16)}'
      : at;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final fields = {for (final e in _c.entries) e.key: e.value.text};
      final visa = widget.board.service == 'visa';
      if (visa) {
        final wrong = TravelDatesEditor.problem(_departure, _return);
        if (wrong != null) {
          setState(() {
            _error = wrong;
            _saving = false;
          });
          return;
        }
        fields['travelDate'] = _departure;
        fields['returnDate'] = _return;
      }
      if (r.posted) {
        // Only the travelling dates changed: save them through travel
        // tracking itself, so every posted visa can take dates here —
        // including one added on its invoice — and the red alert
        // clears at once (owner, 22 Dec).
        final datesChanged = visa &&
            (_departure !=
                    (r.travelDeparture.isNotEmpty
                        ? r.travelDeparture
                        : r.text('travelDate')) ||
                _return !=
                    (r.travelReturn.isNotEmpty
                        ? r.travelReturn
                        : r.text('returnDate')));
        final costNow = num.tryParse(_cost.text.replaceAll(',', '')) ?? 0;
        final onlyDates = datesChanged &&
            _agentId == r.agentId &&
            _vendorId == r.costVendorId &&
            costNow == r.costPkr &&
            fields.entries.every((e) =>
                e.key == 'travelDate' ||
                e.key == 'returnDate' ||
                e.value.trim() == r.text(e.key).trim());
        if (onlyDates) {
          await widget.travelApi.setDates(r.id,
              departure: _departure, returnDate: _return);
          if (!mounted) return;
          Navigator.pop(
              context,
              'Travel dates saved for ${r.text('name')}. '
              'The red alert is clear and Visa Travel Tracking '
              'now counts this visa by its dates.');
          return;
        }
        final costPkr = num.tryParse(_cost.text.replaceAll(',', '')) ?? 0;
        final done = await widget.api.editPosted(r.id,
            agentId: _agentId,
            fields: fields,
            cost: _vendorId.isEmpty
                ? null
                : (vendorId: _vendorId, costPkr: costPkr),
            clearCost: _vendorId.isEmpty && r.costVendorId.isNotEmpty,
            reason: _reason.text.trim());
        if (!mounted) return;
        Navigator.pop(
            context,
            done.moved
                ? 'Moved to ${done.agentName}: invoice ${done.invoice}, '
                    '${moneyPkr(done.amountPkr)}. The old account no '
                    'longer carries this entry.'
                : 'Saved: ${done.agentName}, invoice ${done.invoice}, '
                    '${moneyPkr(done.amountPkr)}.');
      } else {
        // Only what was changed here: the rest may have been corrected
        // elsewhere since this list was read.
        final dated = visa &&
            (_departure !=
                    (r.travelDeparture.isNotEmpty
                        ? r.travelDeparture
                        : r.text('travelDate')) ||
                _return !=
                    (r.travelReturn.isNotEmpty
                        ? r.travelReturn
                        : r.text('returnDate')));
        fields.removeWhere((key, v) =>
            visa && (key == 'travelDate' || key == 'returnDate')
                ? !dated
                : v.trim() ==
                    (key == 'salePkr' && r.salePkr == 0 ? '' : r.text(key))
                        .trim());
        final errors = await widget.api.update(r.id, fields);
        if (errors.isNotEmpty) {
          if (mounted) {
            setState(() {
              _error = errors.join(' ');
              _saving = false;
            });
          }
          return;
        }
        // The account goes on the entry first: it is kept when the
        // posting does not go through, and can be taken off again.
        if (_agentId != r.agentId) {
          await widget.api.allocate([r.id], _agentId);
        }
        if (_agentId.isEmpty) {
          if (!mounted) return;
          Navigator.pop(
              context,
              widget.board.canPost
                  ? 'Entry saved. Choose an agent account and save again '
                      'to post it into that account.'
                  : 'Entry saved. No account is chosen yet.');
          return;
        }
        if (!widget.board.canPost) {
          // This desk has done its part: the posting is Accounts' own.
          if (!mounted) return;
          final account = [
                for (final a in [
                  ...widget.board.agents,
                  ...widget.board.customers,
                ])
                  if (a.id == _agentId) a.name,
              ].firstOrNull ??
              r.agentName;
          Navigator.pop(
              context, 'Saved. $account is chosen; Accounts posts it.');
          return;
        }
        // An account is chosen: saving posts the entry into that
        // account at once (owner, 22 Dec). Before, save only
        // allocated the agent, so the row stayed stuck in Unposted
        // with no confirmation and nothing seemed to move.
        final PostingOutcome outcome;
        try {
          // At the rate just saved, as the server read it: this window
          // must not send its own reading of the box.
          outcome = await widget.api.post([r.id],
              agentId: _agentId,
              departure: dated ? _departure : '',
              returnDate: dated ? _return : '');
        } on PostingFailure catch (e) {
          if (mounted) {
            setState(() {
              _error = 'Saved, but not posted: ${e.message}';
              _saving = false;
            });
          }
          return;
        }
        if (!mounted) return;
        if (outcome.postings.isEmpty) {
          final why = outcome.blocked.isNotEmpty
              ? outcome.blocked.first.reason
              : outcome.failed.isNotEmpty
                  ? outcome.failed.first
                  : outcome.already > 0
                      ? 'it was already posted'
                      : 'it is no longer in the Posting Center';
          setState(() {
            _error = 'Saved, but not posted: $why.';
            _saving = false;
          });
          return;
        }
        final done = outcome.postings.first;
        Navigator.pop(
            context,
            'Saved — Posted into ${done.agent} account '
            '(invoice ${done.invoice}, ${moneyPkr(done.totalPkr)}).');
      }
    } on PostingFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    } on VisaTravelFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    }
  }

  Widget _detail(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 170,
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

  List<Widget> _viewBody() {
    final b = widget.board;
    return [
      Wrap(spacing: 6, runSpacing: 6, children: [
        postingBadge(r.posting),
        if (b.service == 'visa' && r.missingTravelDates)
          MissingTravelDatesBadge(incomplete: r.travelDatesIncomplete),
        if (r.payment.isNotEmpty) postingBadge(r.payment),
        if (!r.posted && r.allocation.isNotEmpty)
          postingBadge(r.allocation),
      ]),
      _section('TRAVELLER'),
      for (final f in b.fields)
        if (f.key != 'agent' && f.key != 'salePkr')
          _detail(f.label, r.text(f.key)),
      if (b.service == 'visa') ...[
        _section('TRAVELLING DATES'),
        _detail('Departure', _departure),
        _detail('Return', _return),
      ],
      _section('ACCOUNT & AMOUNT'),
      _detail('Account', r.agentName),
      _detail('Selling rate', r.salePkr > 0 ? moneyPkr(r.salePkr) : ''),
      // Vendor and cost are Accounts' to see and enter.
      if (b.canPost && r.costVendor.isNotEmpty)
        _detail('Vendor cost',
            '${r.costVendor} · ${moneyPkr(r.costPkr)}'),
      if (r.posted) ...[
        _section('POSTING'),
        _detail('Invoice', r.invoice),
        if (r.description.isNotEmpty)
          _detail('Description', r.description),
        _detail('Posting reference', r.postingRef),
        _detail('Posted by', '${r.postedBy} · ${_when(r.postedAt)}'),
        _detail('Invoice total', moneyPkr(r.invoiceTotalPkr)),
        _detail('Paid on invoice', moneyPkr(r.paidPkr)),
        _detail('Balance on invoice',
            moneyPkr(r.invoiceTotalPkr - r.paidPkr)),
      ],
      _section('IMPORT'),
      _detail('Imported by', '${r.importedBy} · ${_when(r.importedAt)}'),
      if (r.allocatedBy.isNotEmpty)
        _detail(
            'Allocated by', '${r.allocatedBy} · ${_when(r.allocatedAt)}'),
      if (r.edits.isNotEmpty) ...[
        _section('CORRECTIONS'),
        for (final e in r.edits)
          _detail(
              '${e.by} · ${_when(e.at)}',
              '${e.fromAgent} ${moneyPkr(e.fromAmountPkr)} '
                  '(${e.fromInvoice}) to ${e.toAgent} '
                  '${moneyPkr(e.toAmountPkr)} (${e.toInvoice})'
                  '${e.changed.isEmpty ? '' : ' · changed ${e.changed.join(', ')}'}'
                  '${e.reason.isEmpty ? '' : ' · ${e.reason}'}'),
      ],
      if (r.reversals.isNotEmpty) ...[
        _section('REVERSED BEFORE'),
        for (final x in r.reversals)
          _detail('${x.by} · ${_when(x.at)}',
              '${x.invoice} reversed: ${x.reason}'),
      ],
      if (r.posted && !_canEdit)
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

  List<Widget> _editBody() {
    final b = widget.board;
    final accounts = [...b.agents, ...b.customers];
    return [
      if (_error.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_error,
              key: const ValueKey('posting-entry-error'),
              style: AppType.bodySmall(color: cc.error)),
        ),
      if (r.posted)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
              'Saving moves the invoice and ledger with this entry. '
              'Move it to another account and it leaves '
              '${r.agentName} at once; change the rate and the invoice, '
              'statement and balance take the new amount. Nothing is '
              'duplicated, and the correction is kept in the entry\'s '
              'history.',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ),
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
      if (b.service == 'visa') ...[
        Row(children: [
          Expanded(
              child: Text('TRAVELLING DATES',
                  style: AppType.eyebrow(color: cc.textTertiary))),
          if (_departure.isEmpty || _return.isEmpty)
            MissingTravelDatesBadge(
                incomplete: _departure.isEmpty != _return.isEmpty),
        ]),
        const SizedBox(height: 6),
        TravelDatesEditor(
          key: const ValueKey('posting-entry-travel-dates'),
          departure: _departure,
          returnDate: _return,
          onChanged: (d, x) => setState(() {
            _departure = d;
            _return = x;
            _c['travelDate']?.text = d;
            _c['returnDate']?.text = x;
          }),
        ),
        const SizedBox(height: 10),
      ],
      for (final f in b.fields)
        if (f.key != 'agent' &&
            f.key != 'travelDate' &&
            f.key != 'returnDate' &&
            f.type == 'gender')
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _GenderPick(
                key: ValueKey('posting-entry-${f.key}'),
                label: f.label,
                controller: _c[f.key]!),
          )
        else if (f.key != 'agent' &&
            f.key != 'travelDate' &&
            f.key != 'returnDate')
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
                  labelText:
                      '${f.label}${f.required ? ' *' : ''}${f.type == 'date' ? ' (year-month-day)' : ''}'),
            ),
          ),
      if (r.posted && b.vendors.isNotEmpty) ...[
        SearchPickerField(
          key: const ValueKey('posting-entry-vendor'),
          label: 'Vendor (cost)',
          hint: 'No vendor cost',
          icon: Icons.storefront_outlined,
          value: b.vendors.any((v) => v.id == _vendorId) ? _vendorId : '',
          noneLabel: 'No vendor cost',
          options: [
            for (final v in b.vendors)
              PickOption(v.id, v.name, subtitle: v.code, tag: 'Vendor'),
          ],
          onChanged: (v) => setState(() => _vendorId = v),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('posting-entry-cost'),
          controller: _cost,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              isDense: true, labelText: 'Vendor cost (PKR)'),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('posting-entry-reason'),
          controller: _reason,
          decoration: const InputDecoration(
              isDense: true,
              labelText: 'Reason for this correction (kept in history)'),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final name = r.text('name');
    return AlertDialog(
      title: Text(
          '${name.isEmpty ? 'Entry' : name} · '
          '${kPostingServices[widget.board.service] ?? widget.board.service}'
          '${r.posted ? ' · ${r.invoice}' : ''}',
          key: const ValueKey('posting-entry-title')),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _editing ? _editBody() : _viewBody()),
        ),
      ),
      actions: [
        if (_editing)
          TextButton(
              key: const ValueKey('posting-entry-back'),
              onPressed: _saving
                  ? null
                  : () => setState(() {
                        _editing = false;
                        _error = '';
                      }),
              child: const Text('Back to view')),
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Close')),
        if (!_editing && _canEdit)
          FilledButton.icon(
              key: const ValueKey('posting-entry-edit'),
              onPressed: () => setState(() => _editing = true),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit')),
        if (_editing)
          FilledButton(
              key: const ValueKey('posting-entry-save'),
              onPressed: _saving ? null : _save,
              child: Text(_saving
                  ? 'Saving…'
                  : !r.posted &&
                          _agentId.isNotEmpty &&
                          widget.board.canPost
                      ? 'Save & post to account'
                      : 'Save changes')),
      ],
    );
  }
}


/// One big popup screen: every posted visa with no travelling dates
/// (owner, 22 Dec). Roomy rows, search on top, the whole list scrolls
/// inside the popup; a row click opens that traveller's card, and
/// Edit there adds the dates. Saving refreshes this list, so the
/// traveller leaves it and the count drops at once.
class _MissingDatesDialog extends StatefulWidget {
  const _MissingDatesDialog(
      {required this.board,
      required this.api,
      required this.travelApi,
      required this.refresh});
  final PostingBoard board;
  final ServicePostingApi api;
  final VisaTravelApi travelApi;

  /// Reloads the board after a save and hands back the fresh one.
  final Future<PostingBoard?> Function() refresh;

  @override
  State<_MissingDatesDialog> createState() => _MissingDatesDialogState();
}

class _MissingDatesDialogState extends State<_MissingDatesDialog> {
  late PostingBoard _board = widget.board;
  final _search = TextEditingController();
  String _query = '';
  String? _agentKey;
  String? _invoice;
  String _dep = '';
  String _ret = '';
  bool _applying = false;
  String _notice = '';
  String _error = '';

  List<PostingRow> get _missing => [
        for (final r in _board.rows)
          if (r.posted && r.missingTravelDates) r,
      ];

  String _agentOf(PostingRow r) =>
      r.agentName.trim().isEmpty ? 'No agent name' : r.agentName.trim();

  bool _matches(PostingRow r, String q) =>
      q.isEmpty ||
      [r.text('name'), r.text('passportNumber'), r.agentName, r.invoice]
          .join(' ')
          .toLowerCase()
          .contains(q);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refreshBoard() async {
    final fresh = await widget.refresh();
    if (!mounted) return;
    if (fresh != null) {
      setState(() {
        _board = fresh;
        // Step back out of a group that has just emptied.
        if (_invoice != null &&
            !_missing.any(
                (r) => _agentOf(r) == _agentKey && r.invoice == _invoice)) {
          _invoice = null;
        }
        if (_agentKey != null && !_missing.any((r) => _agentOf(r) == _agentKey)) {
          _agentKey = null;
          _invoice = null;
        }
      });
    }
  }

  Future<void> _open(PostingRow row) async {
    final done = await showDialog<String>(
        context: context,
        builder: (_) => _EntryDialog(
            row: row,
            board: _board,
            api: widget.api,
            travelApi: widget.travelApi));
    if (done == null || !mounted) return;
    setState(() => _notice = done);
    await _refreshBoard();
  }

  Future<void> _applyToAll(List<PostingRow> rows) async {
    if (_dep.isEmpty || _ret.isEmpty) {
      setState(() => _error =
          'Select both the departure and return dates, then Apply to all.');
      return;
    }
    final wrong = TravelDatesEditor.problem(_dep, _ret);
    if (wrong != null) {
      setState(() => _error = wrong);
      return;
    }
    setState(() {
      _applying = true;
      _error = '';
      _notice = '';
    });
    var ok = 0;
    final failed = <String>[];
    for (final r in rows) {
      try {
        await widget.travelApi
            .setDates(r.id, departure: _dep, returnDate: _ret);
        ok++;
      } catch (e) {
        failed.add(r.text('name'));
      }
    }
    if (!mounted) return;
    setState(() {
      _applying = false;
      if (ok > 0) {
        _notice = 'Saved — travel dates applied to $ok traveller'
            '${ok == 1 ? '' : 's'} on invoice $_invoice. '
            'The red alert has dropped.';
      }
      if (failed.isNotEmpty) {
        _error = 'Could not save dates for: ${failed.join(', ')}. '
            'They are still in the list below.';
      }
    });
    await _refreshBoard();
  }

  Widget _groupRow({
    required Key key,
    required String title,
    required String sub,
    required String trailing,
    required VoidCallback onTap,
  }) {
    return Material(
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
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
                    const SizedBox(height: 3),
                    Text(sub,
                        style: AppType.bodySmall(color: cc.textSecondary)),
                  ]),
            ),
            Text(trailing,
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, color: cc.textTertiary),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final missing = _missing;
    final q = _query.trim().toLowerCase();
    final shown = missing.where((r) => _matches(r, q)).toList();

    // Group: agent -> invoice -> travellers (owner, 22 Dec: the flat
    // list was messy, the same agent and invoice again and again).
    final byAgent = <String, List<PostingRow>>{};
    for (final r in shown) {
      byAgent.putIfAbsent(_agentOf(r), () => []).add(r);
    }
    final agents = byAgent.keys.toList()
      ..sort((a, b) => byAgent[b]!.length.compareTo(byAgent[a]!.length));

    final agentRows =
        _agentKey == null ? const <PostingRow>[] : (byAgent[_agentKey] ?? []);
    final byInvoice = <String, List<PostingRow>>{};
    for (final r in agentRows) {
      byInvoice.putIfAbsent(r.invoice, () => []).add(r);
    }
    final invoices = byInvoice.keys.toList()
      ..sort((a, b) => byInvoice[b]!.length.compareTo(byInvoice[a]!.length));
    final invoiceRows =
        _invoice == null ? const <PostingRow>[] : (byInvoice[_invoice] ?? []);

    final size = MediaQuery.sizeOf(context);
    return Dialog(
      key: const ValueKey('missing-dates-dialog'),
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: size.width > 1180 ? 1100 : size.width * 0.94,
        height: size.height * 0.88,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration:
                      BoxDecoration(color: cc.error, shape: BoxShape.circle),
                  child: const Icon(Icons.warning_amber_rounded,
                      size: 29, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${missing.length} posted visa'
                            '${missing.length == 1 ? '' : 's'} '
                            'with no travel dates',
                            key: const ValueKey('missing-dates-count'),
                            style: AppType.h2(color: cc.textPrimary)),
                        Text(
                            _invoice != null
                                ? '$_agentKey · Invoice $_invoice — choose '
                                    'the dates once and Apply to all'
                                    '${_board.canPost ? ', or click one '
                                        'traveller to set only theirs' : ''}.'
                                : _agentKey != null
                                    ? '$_agentKey — open an invoice to add '
                                        'dates for all its travellers at once.'
                                    : 'Open a travel agent, then an invoice, '
                                        'and add the travelling dates once '
                                        'for every traveller on it.',
                            style:
                                AppType.bodySmall(color: cc.textSecondary)),
                      ]),
                ),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close)),
              ]),
              if (_notice.isNotEmpty) ...[
                const SizedBox(height: AppSpace.sm),
                Container(
                  key: const ValueKey('missing-dates-saved'),
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: cc.success.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.success),
                  ),
                  child: Row(children: [
                    Icon(Icons.check_circle, size: 19, color: cc.success),
                    const SizedBox(width: 9),
                    Expanded(
                        child: Text(_notice,
                            style: AppType.bodySmall(color: cc.textPrimary)
                                .copyWith(fontWeight: FontWeight.w700))),
                  ]),
                ),
              ],
              if (_error.isNotEmpty) ...[
                const SizedBox(height: AppSpace.sm),
                Text(_error,
                    key: const ValueKey('missing-dates-error'),
                    style: AppType.bodySmall(color: cc.error)
                        .copyWith(fontWeight: FontWeight.w700)),
              ],
              const SizedBox(height: AppSpace.md),
              if (_agentKey != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  child: TextButton.icon(
                    key: const ValueKey('missing-dates-back'),
                    onPressed: _applying
                        ? null
                        : () => setState(() {
                              if (_invoice != null) {
                                _invoice = null;
                              } else {
                                _agentKey = null;
                              }
                              _error = '';
                            }),
                    icon: const Icon(Icons.arrow_back, size: 17),
                    label: Text(_invoice != null
                        ? 'Back to $_agentKey invoices'
                        : 'Back to all travel agents'),
                  ),
                ),
              TextField(
                key: const ValueKey('missing-dates-search'),
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 19),
                  hintText: 'Search name, passport, agent or invoice',
                ),
              ),
              const SizedBox(height: AppSpace.md),
              if (_invoice != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                  ),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TravelDatesEditor(
                            departure: _dep,
                            returnDate: _ret,
                            onChanged: (d, x) => setState(() {
                              _dep = d;
                              _ret = x;
                              _error = '';
                            }),
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        FilledButton.icon(
                          key: const ValueKey('missing-dates-apply-all'),
                          onPressed: _applying || invoiceRows.isEmpty
                              ? null
                              : () => _applyToAll(invoiceRows),
                          icon: const Icon(Icons.done_all, size: 17),
                          label: Text(_applying
                              ? 'Applying…'
                              : 'Apply to all ${invoiceRows.length}'),
                        ),
                      ]),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              Expanded(
                child: missing.isEmpty
                    ? Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.check_circle_outline,
                              size: 44, color: cc.success),
                          const SizedBox(height: 10),
                          Text('All posted visas have travel dates.',
                              key: const ValueKey('missing-dates-done'),
                              style: AppType.body(color: cc.textPrimary)
                                  .copyWith(fontWeight: FontWeight.w700)),
                        ]))
                    : shown.isEmpty
                        ? Center(
                            child: Text('No traveller matches "$_query".',
                                style:
                                    AppType.body(color: cc.textSecondary)))
                        : _invoice != null
                            ? ListView.separated(
                                key: const ValueKey('missing-dates-list'),
                                itemCount: invoiceRows.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, i) {
                                  final r = invoiceRows[i];
                                  return _groupRow(
                                    key: ValueKey('missing-dates-row-${r.id}'),
                                    title: r.text('name'),
                                    sub: [
                                      r.text('passportNumber'),
                                      r.text('visaType'),
                                      if (r.salePkr > 0) moneyPkr(r.salePkr),
                                    ].where((v) => v.isNotEmpty).join(' · '),
                                    trailing:
                                        r.travelDatesIncomplete
                                            ? 'DATES INCOMPLETE'
                                            : 'NO TRAVEL DATES',
                                    onTap: () => _open(r),
                                  );
                                },
                              )
                            : _agentKey != null
                                ? ListView.separated(
                                    key: const ValueKey(
                                        'missing-dates-invoices'),
                                    itemCount: invoices.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (context, i) {
                                      final inv = invoices[i];
                                      final rows = byInvoice[inv]!;
                                      return _groupRow(
                                        key: ValueKey(
                                            'missing-dates-invoice-$inv'),
                                        title: 'Invoice $inv',
                                        sub: '${rows.length} traveller'
                                            '${rows.length == 1 ? '' : 's'} '
                                            'with no travel dates',
                                        trailing: '${rows.length}',
                                        onTap: () => setState(() {
                                          _invoice = inv;
                                          _dep = '';
                                          _ret = '';
                                          _error = '';
                                        }),
                                      );
                                    },
                                  )
                                : ListView.separated(
                                    key:
                                        const ValueKey('missing-dates-agents'),
                                    itemCount: agents.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (context, i) {
                                      final agent = agents[i];
                                      final rows = byAgent[agent]!;
                                      final invCount = rows
                                          .map((r) => r.invoice)
                                          .toSet()
                                          .length;
                                      return _groupRow(
                                        key: ValueKey(
                                            'missing-dates-agent-$agent'),
                                        title: agent,
                                        sub: '$invCount invoice'
                                            '${invCount == 1 ? '' : 's'} · '
                                            '${rows.length} visa'
                                            '${rows.length == 1 ? '' : 's'} '
                                            'with no travel dates',
                                        trailing: '${rows.length}',
                                        onTap: () => setState(() {
                                          _agentKey = agent;
                                          _invoice = null;
                                          _error = '';
                                        }),
                                      );
                                    },
                                  ),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(children: [
                Text('Showing ${shown.length} of ${missing.length}',
                    style: AppType.bodySmall(color: cc.textSecondary)),
                const Spacer(),
                FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done')),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}


/// The manual-check card (owner, 22 Dec): every row says WHY it is
/// here and what its real state is — which account and invoice it is
/// posted on — and is sorted out inside this card in one click:
/// open the entry/invoice, confirm it is posted correctly (it leaves
/// the card and stays out until the invoice changes), or put it back
/// to Unposted. Green confirmation, counts update at once.
class _ManualCheckDialog extends StatefulWidget {
  const _ManualCheckDialog(
      {required this.serviceLabel,
      required this.stuck,
      required this.manual,
      required this.board,
      required this.api,
      required this.travelApi});
  final String serviceLabel;
  final List<StuckRow> stuck;
  final List<StuckRow> manual;
  final PostingBoard board;
  final ServicePostingApi api;
  final VisaTravelApi travelApi;

  @override
  State<_ManualCheckDialog> createState() => _ManualCheckDialogState();
}

class _ManualCheckDialogState extends State<_ManualCheckDialog> {
  late final List<StuckRow> _stuck = [...widget.stuck];
  late final List<StuckRow> _manual = [...widget.manual];
  String _done = '';
  String _error = '';
  String _busyId = '';

  Future<void> _resolve(StuckRow r, String action) async {
    setState(() {
      _busyId = r.id;
      _error = '';
    });
    try {
      final out = await widget.api.manualResolve(r.id, action);
      if (!mounted) return;
      setState(() {
        _stuck.removeWhere((x) => x.id == r.id);
        _manual.removeWhere((x) => x.id == r.id);
        _busyId = '';
        _done = action == 'confirm'
            ? 'Saved — ${out.name} confirmed posted correctly to '
                '${out.agentName} on invoice ${out.invoice}. '
                'Removed from manual check.'
            : 'Saved — ${out.name} is back to Unposted, account '
                'cleared, amount kept. Post it to the right account.';
      });
    } on PostingFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = '';
        _error = e.message;
      });
    }
  }

  Future<void> _approveAllStuck() async {
    setState(() {
      _busyId = 'all';
      _error = '';
    });
    try {
      final n = await widget.api
          .reconcileStuck([for (final r in _stuck) r.id]);
      if (!mounted) return;
      setState(() {
        _stuck.clear();
        _busyId = '';
        _done = 'Saved — $n row${n == 1 ? '' : 's'} back to '
            'Unposted, amounts kept.';
      });
    } on PostingFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = '';
        _error = e.message;
      });
    }
  }

  Future<void> _openEntry(StuckRow r) async {
    PostingRow? row;
    for (final x in widget.board.rows) {
      if (x.id == r.id) row = x;
    }
    if (row == null) {
      setState(() => _error =
          'This entry is not on the board just now — close this card '
          'and refresh, then open it from Posted.');
      return;
    }
    final done = await showDialog<String>(
        context: context,
        builder: (_) => _EntryDialog(
            row: row!,
            board: widget.board,
            api: widget.api,
            travelApi: widget.travelApi));
    if (!mounted || done == null) return;
    setState(() => _done = done);
  }

  Widget _rowCard(StuckRow r, {required bool manual}) {
    final busy = _busyId == r.id;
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
          Text(moneyPkr(r.amountPkr),
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 4),
        Text(
            'Posted to ${r.agentName.isEmpty ? 'no account' : r.agentName}'
            ' · Invoice ${r.invoice}'
            '${r.invoiceStatus.isEmpty ? '' : ' (${r.invoiceStatus})'}',
            style: AppType.bodySmall(color: cc.textSecondary)),
        const SizedBox(height: 4),
        Text('Why here: ${r.reason}',
            style: AppType.bodySmall(color: cc.textPrimary)),
        if (r.paidPkr > 0) ...[
          const SizedBox(height: 4),
          Text(
              'Money was received on this invoice '
              '(${moneyPkr(r.paidPkr)}) — sorting this out does '
              'not move money.',
              style: AppType.bodySmall(color: cc.warning)),
        ],
        const SizedBox(height: AppSpace.sm),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            key: ValueKey('manual-open-${r.id}'),
            onPressed: busy ? null : () => _openEntry(r),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Open entry / invoice'),
          ),
          if (manual)
            FilledButton.icon(
              key: ValueKey('manual-confirm-${r.id}'),
              onPressed: busy ? null : () => _resolve(r, 'confirm'),
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Posted correctly — confirm'),
            ),
          OutlinedButton.icon(
            key: ValueKey('manual-unpost-${r.id}'),
            onPressed: busy ? null : () => _resolve(r, 'unpost'),
            icon: const Icon(Icons.undo, size: 16),
            label: const Text('Wrong — back to Unposted'),
          ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final total = _stuck.length + _manual.length;
    return Dialog(
      key: const ValueKey('manual-check-dialog'),
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: size.width > 980 ? 920 : size.width * 0.94,
        height: size.height * 0.84,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              total == 0
                                  ? 'All sorted out'
                                  : '$total ${widget.serviceLabel} '
                                      'row${total == 1 ? '' : 's'} to '
                                      'check',
                              key: const ValueKey('manual-check-count'),
                              style:
                                  AppType.h2(color: cc.textPrimary)),
                          Text(
                              'Each row says why it is here and where '
                              'it is posted. Sort it out here: confirm '
                              'it is posted correctly, open the entry, '
                              'or put it back to Unposted. Nothing '
                              'moves until you choose.',
                              style: AppType.bodySmall(
                                  color: cc.textSecondary)),
                        ]),
                  ),
                  IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close)),
                ]),
                if (_done.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.md),
                  Container(
                    key: const ValueKey('manual-check-done'),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: cc.success.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: cc.success),
                    ),
                    child: Row(children: [
                      Icon(Icons.check_circle, color: cc.success),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_done)),
                    ]),
                  ),
                ],
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.md),
                  Container(
                    key: const ValueKey('manual-check-error'),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: cc.error.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: cc.error),
                    ),
                    child: Text(_error),
                  ),
                ],
                const SizedBox(height: AppSpace.md),
                Expanded(
                  child: total == 0
                      ? Center(
                          child: Text(
                              'Nothing left to check. Every posted '
                              'row is on its invoice.',
                              style: AppType.body(
                                  color: cc.textSecondary)))
                      : ListView(children: [
                          if (_manual.isNotEmpty) ...[
                            Text(
                                'Need a manual check '
                                '(${_manual.length})',
                                style: AppType.body(
                                        color: cc.textPrimary)
                                    .copyWith(
                                        fontWeight: FontWeight.w700)),
                            const SizedBox(height: AppSpace.sm),
                            for (final r in _manual)
                              _rowCard(r, manual: true),
                          ],
                          if (_stuck.isNotEmpty) ...[
                            const SizedBox(height: AppSpace.sm),
                            Text(
                                'Taken off their invoice, still '
                                'showing the old account '
                                '(${_stuck.length})',
                                style: AppType.body(
                                        color: cc.textPrimary)
                                    .copyWith(
                                        fontWeight: FontWeight.w700)),
                            const SizedBox(height: AppSpace.sm),
                            for (final r in _stuck)
                              _rowCard(r, manual: false),
                          ],
                        ]),
                ),
                const SizedBox(height: AppSpace.md),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close')),
                  if (_stuck.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    FilledButton(
                        key: const ValueKey('posting-stuck-approve'),
                        onPressed:
                            _busyId.isEmpty ? _approveAllStuck : null,
                        child: Text('Put ${_stuck.length} back to '
                            'Unposted')),
                  ],
                ]),
              ]),
        ),
      ),
    );
  }
}

/// The rows automatic sync already brought back Unposted, in one
/// popup (owner, 22 Dec: See Unposted showed nothing up front).
/// Each row says which invoice it came off and why; a click opens
/// its card, ready to post to the right account. Saving there
/// posts the row, shows the green confirmation here, and the row
/// leaves this list with the count dropping at once (owner,
/// 22 Dec: it stayed stuck with no sign anything had moved).
class _ReturnedDialog extends StatefulWidget {
  const _ReturnedDialog(
      {required this.serviceLabel,
      required this.board,
      required this.api,
      required this.travelApi,
      required this.refresh});
  final String serviceLabel;
  final PostingBoard board;
  final ServicePostingApi api;
  final VisaTravelApi travelApi;

  /// Reloads the board after a save and hands back the fresh one.
  final Future<PostingBoard?> Function() refresh;

  @override
  State<_ReturnedDialog> createState() => _ReturnedDialogState();
}

class _ReturnedDialogState extends State<_ReturnedDialog> {
  late PostingBoard _board = widget.board;
  String _saved = '';

  List<PostingRow> get _rows => [
        for (final r in _board.rows)
          if (!r.posted &&
              r.reversals
                  .any((x) => x.reason.contains('back to Unposted')))
            r,
      ];

  Future<void> _open(PostingRow row) async {
    final done = await showDialog<String>(
        context: context,
        builder: (_) => _EntryDialog(
            row: row,
            board: _board,
            api: widget.api,
            travelApi: widget.travelApi));
    if (done == null || !mounted) return;
    final fresh = await widget.refresh();
    if (!mounted) return;
    setState(() {
      if (fresh != null) _board = fresh;
      _saved = done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final rows = _rows;
    return Dialog(
      key: const ValueKey('returned-dialog'),
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: size.width > 980 ? 920 : size.width * 0.94,
        height: size.height * 0.82,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                              style:
                                  AppType.h2(color: cc.textPrimary)),
                          Text(
                              'Taken off an invoice or agent account, '
                              'so they came back by themselves. The '
                              'selling amount is kept; click a row, '
                              'choose the right account and save — it '
                              'posts into that account at once.',
                              style: AppType.bodySmall(
                                  color: cc.textSecondary)),
                        ]),
                  ),
                  IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close)),
                ]),
                if (_saved.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.md),
                  Container(
                    key: const ValueKey('returned-saved'),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: cc.success.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: cc.success),
                    ),
                    child: Row(children: [
                      Icon(Icons.check_circle,
                          size: 20, color: cc.success),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_saved,
                            style: AppType.bodySmall(
                                    color: cc.textPrimary)
                                .copyWith(fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                ],
                const SizedBox(height: AppSpace.md),
                Expanded(
                  child: rows.isEmpty
                      ? Center(
                          child: Text(
                              'All posted. Nothing is waiting here.',
                              style: AppType.body(
                                  color: cc.textSecondary)))
                      : ListView.separated(
                          key: const ValueKey('returned-list'),
                          itemCount: rows.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final r = rows[i];
                            final back = r.reversals.lastWhere(
                                (x) =>
                                    x.reason.contains('back to Unposted'),
                                orElse: () => r.reversals.last);
                            return Material(
                              color: cc.surface,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.md),
                              child: InkWell(
                                key: ValueKey('returned-row-${r.id}'),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                onTap: () => _open(r),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                        AppRadius.md),
                                    border: Border.all(color: cc.line),
                                  ),
                                  child: Row(children: [
                                    Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                r.text('name').isEmpty
                                                    ? 'Entry ${r.line}'
                                                    : r.text('name'),
                                                style: AppType.body(
                                                        color:
                                                            cc.textPrimary)
                                                    .copyWith(
                                                        fontWeight:
                                                            FontWeight
                                                                .w700)),
                                            const SizedBox(height: 3),
                                            Text(back.reason,
                                                style: AppType.bodySmall(
                                                    color: cc
                                                        .textSecondary)),
                                          ]),
                                    ),
                                    const SizedBox(width: 14),
                                    Text(
                                        r.salePkr > 0
                                            ? moneyPkr(r.salePkr)
                                            : '',
                                        style: AppType.bodySmall(
                                                color: cc.textPrimary)
                                            .copyWith(
                                                fontWeight:
                                                    FontWeight.w700)),
                                    const SizedBox(width: 6),
                                    Icon(Icons.chevron_right,
                                        color: cc.textTertiary),
                                  ]),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: AppSpace.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done')),
                ),
              ]),
        ),
      ),
    );
  }
}

class _PreviewDialog extends StatelessWidget {
  const _PreviewDialog(
      {required this.file, required this.result, required this.fields});
  final String file;
  final ImportResult result;
  final List<PostingField> fields;

  @override
  Widget build(BuildContext context) {
    final r = result;
    return AlertDialog(
      title: Text('Check $file'),
      content: SizedBox(
        width: 640,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                '${r.total} rows: ${r.valid} valid, ${r.invalid} with '
                'problems, ${r.duplicates} already imported.',
                key: const ValueKey('posting-preview-count'),
                style: AppType.body().copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            if (r.rows.any((x) => '${x.fields['status'] ?? ''}'.isNotEmpty))
              Text(
                  'Issued ${r.rows.where((x) => x.fields['status'] == 'issued').length} · '
                  'Void ${r.rows.where((x) => x.fields['status'] == 'void').length} · '
                  'Refund ${r.rows.where((x) => x.fields['status'] == 'refund').length}. '
                  'A missing amount still imports; write it manually when posting.',
                  key: const ValueKey('posting-preview-status'),
                  style: AppType.bodySmall(color: cc.textSecondary)
                      .copyWith(fontWeight: FontWeight.w600)),
            Text(
                'Rows with problems are imported as Failed so they can be '
                'corrected; rows already imported are skipped.',
                style: AppType.bodySmall(color: cc.textSecondary)),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: r.rows.length,
                itemBuilder: (context, i) {
                  final x = r.rows[i];
                  final bad = x.errors.isNotEmpty || x.already.isNotEmpty;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                            bad
                                ? Icons.error_outline
                                : Icons.check_circle_outline,
                            size: 16,
                            color: bad ? cc.error : cc.success),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                              'Row ${x.line}: ${[
                                for (final f in fields.take(6))
                                  '${x.fields[f.key] ?? ''}',
                              ].where((s) => s.isNotEmpty).join(' · ')}'
                              '${x.agentName.isEmpty ? '' : ' › ${x.agentName}'}'
                              '${bad ? '\n${[...x.errors, if (x.already.isNotEmpty) x.already].join(' ')}' : ''}',
                              style: AppType.bodySmall(
                                  color: bad ? cc.error : cc.textPrimary)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            key: const ValueKey('posting-preview-import'),
            autofocus: true,
            onPressed: r.valid + r.invalid == 0
                ? null
                : () => Navigator.pop(context, true),
            child: Text('Import ${r.valid + r.invalid} rows')),
      ],
    );
  }
}

class _EditDialog extends StatefulWidget {
  const _EditDialog(
      {required this.row, required this.fields, required this.api});
  final PostingRow row;
  final List<PostingField> fields;
  final ServicePostingApi api;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _c = {
    for (final f in widget.fields)
      if (f.key != 'agent')
        f.key: TextEditingController(
            text: f.key == 'salePkr' && widget.row.salePkr == 0
                ? ''
                : widget.row.text(f.key)),
  };
  late List<String> _errors = widget.row.errors;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final errors = await widget.api
          .update(widget.row.id, {for (final e in _c.entries) e.key: e.value.text});
      if (!mounted) return;
      if (errors.isEmpty) return Navigator.pop(context, true);
      setState(() {
        _errors = errors;
        _saving = false;
      });
    } on PostingFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _errors = [e.message];
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Correct row ${widget.row.line}'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_errors.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_errors.join(' '),
                      key: const ValueKey('posting-edit-errors'),
                      style: AppType.bodySmall(color: cc.error)),
                ),
              for (final f in widget.fields)
                if (f.key != 'agent' && f.type == 'gender')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _GenderPick(
                        key: ValueKey('posting-edit-${f.key}'),
                        label: '${f.label}${f.need ? ' (fill in later)' : ''}',
                        controller: _c[f.key]!),
                  )
                else if (f.key != 'agent')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      key: ValueKey('posting-edit-${f.key}'),
                      controller: _c[f.key],
                      autofocus: f.key == widget.fields.first.key,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                          isDense: true,
                          labelText:
                              '${f.label}${f.required ? ' *' : f.need ? ' (fill in later)' : ''}${f.type == 'date' ? ' (year-month-day)' : ''}'),
                      onSubmitted: f.key == widget.fields.last.key
                          ? (_) => _save()
                          : null,
                    ),
                  ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              key: const ValueKey('posting-edit-save'),
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save')),
        ],
      );
}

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
    return DropdownButtonFormField<String>(
      initialValue: now,
      isDense: true,
      decoration: InputDecoration(isDense: true, labelText: widget.label),
      items: [
        for (final o in options)
          DropdownMenuItem(value: o, child: Text(o.isEmpty ? 'Not given' : o)),
      ],
      onChanged: (v) => setState(() => widget.controller.text = v ?? ''),
    );
  }
}
