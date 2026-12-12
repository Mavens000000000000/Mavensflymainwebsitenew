/// Import & Posting: per service (visa, ticket, hotel, transport) a
/// sheet is imported, rows are allocated to a travel agent in bulk and
/// Accounts posts them to the agent's account. Built for the keyboard:
/// `/` search, Ctrl+A tick all shown, Ctrl+Enter post, Esc clear.
library;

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
import '../../data/traveller_lists.dart'
    show travellerFileTable, TravellerListFailure;
import 'transaction_panel.dart' show TransactionDialog;
import 'traveller_lists.dart' show travellerFilePickerProvider;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

const _views = <String, String>{
  'all': 'All imported',
  'ready': 'Ready for posting',
  'unallocated': 'Not allocated',
  'allocated': 'Allocated',
  'posted': 'Posted to agent account',
  'pending': 'Payment pending',
  'paid': 'Fully paid',
  'failed': 'Failed or rejected',
};

bool _inView(String view, PostingRow r) => switch (view) {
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
    'Posted to Agent Account' || 'Fully Paid' => StatusChip.confirmed(text),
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
  const ServicePostingScreen({super.key, this.embedded = false});

  /// True inside the Posting Center, which already shows a title.
  final bool embedded;

  @override
  ConsumerState<ServicePostingScreen> createState() => _State();
}

class _State extends ConsumerState<ServicePostingScreen> {
  String _service = 'visa';
  String _view = 'all';
  String _query = '';
  String _agentFilter = '';
  PostingBoard? _board;
  String? _error;
  bool _loading = true;
  bool _busy = false;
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
      final b = await _api.board(_service);
      if (!mounted) return;
      setState(() {
        _board = b;
        _error = null;
        _loading = false;
        _picked.removeWhere((id) => !b.rows.any((r) => r.id == id));
      });
    } on PostingFailure catch (e) {
      if (!mounted) return;
      // A desk opened on a service that is not its own: go to its own.
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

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

  void _tickAllShown() => setState(() {
        final open = [
          for (final r in _shown)
            // Failed rows are ticked only from their own view.
            if (!r.posted && (!r.failed || _view == 'failed')) r.id,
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
    await exportSheet('$_service-import-template.xlsx', t[0], [t[1]]);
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
            file: file.name, result: preview, fields: _board!.fields));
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
    if (ids.isEmpty) return _say('Tick the rows to allocate first.');
    if (_agentId.isEmpty) return _say('Choose the travel agent first.');
    final r = await _run(() => _api.allocate(ids, _agentId));
    if (r == null || !mounted) return;
    _say('${r.done} allocated to ${_agent.text}.');
    await _load(quiet: true);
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
    await _load(quiet: true);
  }

  Future<void> _post() async {
    if (_board?.canPost != true) return;
    final rows = [
      for (final r in _pickedRows)
        if (!r.posted) r,
    ];
    if (rows.isEmpty) return _say('Tick the rows to post first.');
    final stuck = rows.where((r) => !r.ready).toList();
    if (stuck.isNotEmpty) {
      return _say('${stuck.length} ticked row'
          '${stuck.length == 1 ? ' is' : 's are'} not ready. First: row '
          '${stuck.first.line}, ${stuck.first.block}');
    }
    final byAgent = <String, (int, int)>{};
    for (final r in rows) {
      final was = byAgent[r.agentName] ?? (0, 0);
      byAgent[r.agentName] = (was.$1 + 1, was.$2 + r.salePkr);
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Post to agent account?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final e in byAgent.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                          '${e.key}: ${e.value.$1} row'
                          '${e.value.$1 == 1 ? '' : 's'}, '
                          '${moneyPkr(e.value.$2)}',
                          key: ValueKey('post-confirm-${e.key}')),
                    ),
                  const SizedBox(height: 8),
                  const Text('Each agent gets one invoice with a line per '
                      'row, and the sale is entered in the ledger. This '
                      'cannot be undone here.'),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('post-confirm'),
                    autofocus: true,
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Post')),
              ],
            ));
    if (ok != true) return;
    final r = await _run(() => _api.post([for (final x in rows) x.id]));
    if (r == null || !mounted) return;
    _say(r.postings.isEmpty
        ? 'Nothing new was posted: these rows were already posted.'
        : 'Posted: ${[
            for (final p in r.postings)
              '${p.rows} to ${p.agent} on ${p.invoice}',
          ].join('; ')}.');
    setState(() {
      _picked.clear();
      _view = 'posted';
    });
    await _load(quiet: true);
  }

  Future<void> _reverse(PostingRow row) async {
    final b = _board!;
    final same = [
      for (final r in b.rows)
        if (r.invoice == row.invoice) r,
    ];
    final total = same.fold<int>(0, (a, r) => a + r.salePkr);
    final reason = TextEditingController();
    final why = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('Reverse posting ${row.invoice}?'),
              content: SizedBox(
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
              ),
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

  Future<void> _edit(PostingRow row) async {
    final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _EditDialog(
            row: row, fields: _board!.fields, api: _api));
    if (saved == true) await _load(quiet: true);
  }

  Future<void> _payments(PostingRow row) async {
    final snap = await FirebaseFirestore.instance
        .doc('invoices/${row.invoice}')
        .get();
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
    final b = _board;
    final services = b?.services ?? kPostingServices.keys.toList();
    return SizedBox(
      child: SizedBox(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.embedded)
                const SectionToolbar(
                  title: 'Import & Posting',
                  subtitle: 'Import a sheet, allocate the rows to a travel '
                      'agent, and Accounts posts them to the agent\'s '
                      'account.',
                ),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in services)
                  ChoiceChip(
                    key: ValueKey('posting-service-$s'),
                    label: Text('${kPostingServices[s]} posting'),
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

  Widget _body(PostingBoard b) {
    final shown = _shown;
    final picked = _pickedRows;
    final pickedTotal = picked.fold<int>(0, (a, r) => a + r.salePkr);
    int count(String v) => b.rows.where((r) => _inView(v, r)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final v in _views.entries)
            FilterChip(
              key: ValueKey('posting-view-${v.key}'),
              label: Text('${v.value} ${count(v.key)}'),
              selected: _view == v.key,
              onSelected: (_) => setState(() => _view = v.key),
            ),
        ]),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 240,
              child: TextField(
                key: const ValueKey('posting-search'),
                focusNode: _search,
                decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Search name, passport, type, date  ( / )'),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            DropdownMenu<String>(
              key: const ValueKey('posting-agent-filter'),
              width: 200,
              label: const Text('Show agent'),
              initialSelection: _agentFilter,
              onSelected: (v) => setState(() => _agentFilter = v ?? ''),
              dropdownMenuEntries: [
                const DropdownMenuEntry(value: '', label: 'All agents'),
                for (final a in b.agents)
                  DropdownMenuEntry(value: a.id, label: a.name),
              ],
            ),
            if (b.canImport) ...[
              OutlinedButton.icon(
                key: const ValueKey('posting-template'),
                onPressed: _template,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Template'),
              ),
              FilledButton.icon(
                key: const ValueKey('posting-import'),
                onPressed: _busy ? null : _import,
                icon: const Icon(Icons.upload_file_outlined, size: 18),
                label: const Text('Import Excel or CSV'),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                  '${picked.length} ticked · ${moneyPkr(pickedTotal)}',
                  key: const ValueKey('posting-picked'),
                  style: AppType.body().copyWith(fontWeight: FontWeight.w600)),
              if (b.canImport) ...[
                DropdownMenu<String>(
                  key: const ValueKey('posting-agent'),
                  controller: _agent,
                  width: 240,
                  enableFilter: true,
                  requestFocusOnTap: true,
                  label: const Text('Travel agent'),
                  onSelected: (v) => setState(() => _agentId = v ?? ''),
                  dropdownMenuEntries: [
                    for (final a in b.agents)
                      DropdownMenuEntry(value: a.id, label: a.name),
                  ],
                ),
                OutlinedButton(
                  key: const ValueKey('posting-allocate'),
                  onPressed: _busy ? null : _allocate,
                  child: const Text('Allocate'),
                ),
                TextButton(
                  key: const ValueKey('posting-reject'),
                  onPressed: _busy ? null : _reject,
                  child: const Text('Set aside'),
                ),
              ],
              if (b.canPost)
                FilledButton.icon(
                  key: const ValueKey('posting-post'),
                  onPressed: _busy ? null : _post,
                  icon: const Icon(Icons.point_of_sale_outlined, size: 18),
                  label: const Text('Post to agent account'),
                )
              else
                Text('Accounts posts allocated rows.',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              if (_busy)
                const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
            'Keys: / search · Ctrl+A tick all shown · Ctrl+Enter post · '
            'Esc clear ticks. Click a row to tick it; the pencil corrects it.',
            style: AppType.bodySmall(color: cc.textTertiary)),
        const SizedBox(height: AppSpace.sm),
        Expanded(
          child: shown.isEmpty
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
                  onPayments: _payments,
                  onReverse: b.canPost ? _reverse : null,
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
      ],
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({
    required this.board,
    required this.rows,
    required this.picked,
    required this.onTick,
    required this.onTickAll,
    required this.onEdit,
    required this.onPayments,
    required this.onReverse,
  });

  final PostingBoard board;
  final List<PostingRow> rows;
  final Set<String> picked;
  final void Function(PostingRow) onTick;
  final VoidCallback onTickAll;
  final void Function(PostingRow)? onEdit;
  final void Function(PostingRow) onPayments;
  final void Function(PostingRow)? onReverse;

  @override
  Widget build(BuildContext context) {
    final cols = [
      for (final f in board.fields)
        if (f.required) f,
    ].take(5).toList();
    const wField = 120.0;
    final width = 44 + 48 + cols.length * wField + 160 + 100 + 400 + 180 + 96;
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
    final open = rows.where((r) => !r.posted && !r.failed).toList();
    return Scrollbar(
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
                  width: 44,
                  child: Checkbox(
                    key: const ValueKey('posting-tick-all'),
                    value: open.isNotEmpty &&
                        open.every((r) => picked.contains(r.id)),
                    onChanged: open.isEmpty ? null : (_) => onTickAll(),
                  ),
                ),
                cell(48, txt('Row', head: true)),
                for (final f in cols) cell(wField, txt(f.label, head: true)),
                cell(160, txt('Agent', head: true)),
                cell(100, txt('Sale (PKR)', head: true), right: true),
                cell(400, txt('Status', head: true)),
                cell(180, txt('Posting reference', head: true)),
                const SizedBox(width: 96),
              ]),
            ),
            Expanded(
              child: ListView.builder(
                itemExtent: 46,
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  final on = picked.contains(r.id);
                  return InkWell(
                    key: ValueKey('posting-row-${r.id}'),
                    onTap: r.posted ? null : () => onTick(r),
                    child: Container(
                      decoration: BoxDecoration(
                          color: on ? cc.ink50 : null,
                          border:
                              Border(bottom: BorderSide(color: cc.line))),
                      child: Row(children: [
                        SizedBox(
                          width: 44,
                          child: r.posted
                              ? Icon(Icons.check_circle,
                                  size: 18, color: cc.success)
                              : Checkbox(
                                  value: on, onChanged: (_) => onTick(r)),
                        ),
                        cell(48, txt('${r.line}')),
                        for (final f in cols)
                          cell(wField, txt(r.text(f.key))),
                        cell(160, txt(r.agentName.isEmpty ? '—' : r.agentName)),
                        cell(100,
                            txt(r.salePkr > 0 ? money(r.salePkr) : '—'),
                            right: true),
                        cell(
                            400,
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
                            180,
                            r.posted
                                ? Tooltip(
                                    message: 'Posted ${r.postedAt.length >= 10 ? r.postedAt.substring(0, 10) : ''} '
                                        'by ${r.postedBy} (${r.postingRef}). '
                                        'Paid ${moneyPkr(r.paidPkr)}.',
                                    child: txt(r.invoice))
                                : txt('—')),
                        SizedBox(
                          width: 96,
                          child: r.posted
                              ? Row(children: [
                                  IconButton(
                                      key: ValueKey('posting-pay-${r.id}'),
                                      tooltip: 'Payments on ${r.invoice}',
                                      icon: const Icon(
                                          Icons.payments_outlined,
                                          size: 18),
                                      onPressed: () => onPayments(r)),
                                  if (onReverse != null && r.paidPkr == 0)
                                    IconButton(
                                        key: ValueKey(
                                            'posting-reverse-${r.id}'),
                                        tooltip:
                                            'Reverse posting ${r.invoice}',
                                        icon: const Icon(Icons.undo,
                                            size: 18),
                                        onPressed: () => onReverse!(r)),
                                ])
                              : onEdit == null
                                  ? null
                                  : IconButton(
                                      key: ValueKey('posting-edit-${r.id}'),
                                      tooltip: 'Correct this row',
                                      icon: const Icon(Icons.edit_outlined,
                                          size: 18),
                                      onPressed: () => onEdit!(r)),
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
                                for (final f in fields.take(4))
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
                if (f.key != 'agent')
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
                              '${f.label}${f.required ? ' *' : ''}${f.type == 'date' ? ' (year-month-day)' : ''}'),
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
