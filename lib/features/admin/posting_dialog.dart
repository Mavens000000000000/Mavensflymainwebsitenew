/// Post to agent account: the agent, the rate of every ticked row and,
/// where there is one, its vendor and cost are entered here, checked,
/// totalled, and sent in one posting. A row that is not complete is
/// named with its reason and held back; the others post.
library;

import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/service_posting.dart';
import '../../core/utils/format.dart';
import 'travel_dates_editor.dart';
import 'widgets/admin_ui.dart' show confirmDialog;
import 'widgets/missing_travel_dates_alert.dart';
import 'widgets/fx_convert.dart';
import 'widgets/search_picker.dart';

/// What the dialog hands back to be posted.
class PostingRequest {
  const PostingRequest(this.ids, this.agentId, this.rates, this.costs,
      {this.departure = '',
      this.returnDate = '',
      this.description = '',
      this.rateFx = const {},
      this.costFx = const {}});

  /// Rows priced in another currency: what was typed and the ROE used.
  final Map<String, PostingFx> rateFx;
  final Map<String, PostingFx> costFx;

  /// Optional travel dates for the ticked visas, `YYYY-MM-DD` or ''.
  final String departure;
  final String returnDate;

  /// Optional extra information about this invoice (owner, 21 Dec):
  /// written once for the whole posting, shown on the invoice, its
  /// lines and the statement. Empty changes nothing.
  final String description;
  final List<String> ids;
  final String agentId;
  final Map<String, num> rates;
  final Map<String, ({String vendorId, num costPkr})> costs;
}

num _pkr(String v) =>
    parseAmount(v.replaceAll(
        RegExp(r'rs\.?|pkr', caseSensitive: false), '')) ??
    0;

class PostToAccountDialog extends StatefulWidget {
  const PostToAccountDialog(
      {super.key,
      required this.board,
      required this.rows,
      this.post,
      this.showProfit = false,
      this.addParty = createPostingParty});

  /// Profit under the rows: the CEO only.
  final bool showProfit;

  /// Sends the posting. With it the window stays open, with everything
  /// typed, until the server has answered yes.
  final Future<PostingOutcome> Function(PostingRequest ask)? post;

  /// Adds a vendor or customer without leaving the posting.
  final PostingPartyCreator addParty;
  final PostingBoard board;
  final List<PostingRow> rows;

  @override
  State<PostToAccountDialog> createState() => _State();
}

class _State extends State<PostToAccountDialog> {
  // CEO tickets: the rate box is selling (or refund to customer on a
  // void/refund row), the cost box is airline cost (or refund from
  // airline). A missing sheet amount is written here manually.
  late final Map<String, TextEditingController> _rate = {
    for (final r in widget.rows)
      r.id: TextEditingController(
          text: r.voidRefund
              ? (r.refundToCustomerPkr > 0 ? '${r.refundToCustomerPkr}' : '')
              : (r.salePkr > 0 ? '${r.salePkr}' : '')),
  };
  late final Map<String, TextEditingController> _cost = {
    for (final r in widget.rows)
      r.id: TextEditingController(
          text: r.voidRefund
              ? (r.airlineRefundPkr > 0 ? '${r.airlineRefundPkr}' : '')
              : (r.costPkr > 0
                  ? '${r.costPkr}'
                  : (r.importedCostPkr > 0 ? '${r.importedCostPkr}' : ''))),
  };
  // Margin added on the imported cost makes the selling amount.
  late final Map<String, TextEditingController> _margin = {
    for (final r in widget.rows) r.id: TextEditingController(),
  };
  late final Map<String, String> _vendor = {
    for (final r in widget.rows) r.id: r.costVendorId,
  };
  // Visas only, always shown: posting never waits on them, but the
  // dates are how Visa Travel Tracking knows who goes and returns.
  // Prefilled when every ticked row already carries the same dates.
  late String _departure = _sharedDate('travelDate');
  late String _return = _sharedDate('returnDate');

  String _sharedDate(String key) {
    final values = {for (final r in widget.rows) r.text(key)};
    return values.length == 1 ? values.first : '';
  }
  final _description = TextEditingController();
  final _allRate = TextEditingController();
  final _allCost = TextEditingController();
  String _agentId = '';
  String _allVendor = '';

  /// The currency amount and ROE in the "for all" boxes, and what each
  /// row took from them with the rupees it came to.
  FxPrice? _allRateFx;
  FxPrice? _allCostFx;
  final Map<String, (FxPrice, num)> _rateFx = {};
  final Map<String, (FxPrice, num)> _costFx = {};
  bool _tried = false;
  bool _sending = false;
  String _refused = '';

  /// The server takes this many rows in one posting.
  static const _most = 200;

  /// Accounts named in the first sentence before "and N more".
  static const _namedMost = 3;

  /// The rows keep at least this much height (the list itself 90, in
  /// its 1 px frame); the head above them scrolls first.
  static const _rowsLeast = 92.0;

  bool get _costs => widget.board.canPost;

  /// B2B posts to a travel agent; B2C to a direct customer.
  bool _b2c = false;
  late final List<PostingAgent> _vendors = [...widget.board.vendors];
  late final List<PostingAgent> _customers = [...widget.board.customers];

  static const _addNew = '__add__';

  /// Asks the name (and, for a vendor, where it is) and adds it.
  Future<PostingAgent?> _add(String type) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    var city = '';
    var error = '';
    var busy = false;
    final made = await showDialog<PostingAgent>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: Text(type == 'vendor' ? 'Add new vendor' : 'Add new customer'),
          content: SingleChildScrollView(child: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                key: const ValueKey('add-party-name'),
                controller: name,
                autofocus: true,
                decoration: InputDecoration(
                    labelText:
                        type == 'vendor' ? 'Vendor name *' : 'Customer name *'),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('add-party-phone'),
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              if (type == 'vendor') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const ValueKey('add-party-city'),
                  initialValue: city,
                  decoration: const InputDecoration(labelText: 'Location'),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Not said')),
                    for (final c in kVendorLocations)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => set(() => city = v ?? ''),
                ),
              ],
              if (error.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(error, style: AppType.bodySmall(color: cc.error)),
              ],
            ]),
          )),
          actions: [
            TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              key: const ValueKey('add-party-save'),
              onPressed: busy
                  ? null
                  : () async {
                      if (name.text.trim().length < 2) {
                        return set(() => error = 'Write the name.');
                      }
                      set(() => busy = true);
                      try {
                        final p = await widget.addParty(
                            type: type,
                            name: name.text.trim(),
                            phone: phone.text.trim(),
                            city: city);
                        if (context.mounted) Navigator.pop(context, p);
                      } catch (e) {
                        set(() {
                          busy = false;
                          error = e is PostingFailure ? e.message : '$e';
                        });
                      }
                    },
              child: Text(busy ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
    if (made == null || !mounted) return null;
    setState(() {
      final list = type == 'vendor' ? _vendors : _customers;
      if (!list.any((x) => x.id == made.id)) list.add(made);
    });
    return made;
  }

  Future<void> _pickVendor(String? v, void Function(String id) set) async {
    if (v == _addNew) {
      final made = await _add('vendor');
      if (made != null) setState(() => set(made.id));
      return;
    }
    setState(() => set(v ?? ''));
  }

  @override
  void initState() {
    super.initState();
    // One agent already allocated to all of them: start on that agent.
    // The one agent the postable rows share is pre-chosen; a held row
    // (failed its checks, so it has no agent and cannot post anyway)
    // does not unchoose it now that the top tick marks failed rows too
    // (owner, 22 Dec).
    final agents = {
      for (final r in widget.rows)
        if (!r.failed) r.agentId,
    };
    if (agents.length == 1) {
      _agentId = agents.first;
      _b2c = widget.board.customers.any((c) => c.id == _agentId);
    }
  }

  @override
  void dispose() {
    for (final c in [..._rate.values, ..._cost.values, ..._margin.values, _allRate, _allCost, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Whom this posting charges, said by name.
  String _accountsHere(List<PostingRow> ok) {
    final n = <String, int>{};
    for (final r in ok) {
      final id = _agentOf(r);
      final name = [...widget.board.agents, ..._customers]
          .where((a) => a.id == id)
          .firstOrNull
          ?.name;
      if (name != null) n[name] = (n[name] ?? 0) + 1;
    }
    if (n.length < 2) {
      return 'One invoice is raised for '
          '${n.isEmpty ? (_b2c ? 'the customer' : 'the agent') : n.keys.first}';
    }
    // At most three named, then "and N more": naming thirty took the
    // room of the rows (release 23 review, major 2).
    final named = n.entries
        .take(_namedMost)
        .map((e) => '${e.key} (${e.value})')
        .join(', ');
    final more = n.length - _namedMost;
    return '${n.length} accounts, ${n.length} invoices: $named'
        '${more > 0 ? ' and $more more' : ''}; each';
  }

  String _agentOf(PostingRow r) =>
      _agentId.isNotEmpty ? _agentId : (_b2c ? '' : r.agentId);

  /// Why this row would be held back; '' when it can post.
  String _why(PostingRow r) {
    final out = <String>[
      if (r.failed) 'Validation required',
      if (_agentOf(r).isEmpty)
        _b2c ? 'Customer not selected' : 'Agent not selected',
      if (_pkr(_rate[r.id]!.text) <= 0)
        r.voidRefund ? 'Refund to customer required' : widget.board.ceoAmounts ? 'Selling amount required' : 'Rate required',
      if (_costs &&
          (_pkr(_cost[r.id]!.text) > 0) != (_vendor[r.id] ?? '').isNotEmpty)
        (_vendor[r.id] ?? '').isEmpty ? 'Vendor missing' : 'Cost missing',
    ];
    return out.join(' · ');
  }

  void _applyAll() => setState(() {
        for (final r in widget.rows) {
          if (_allRate.text.trim().isNotEmpty) {
            _rate[r.id]!.text = _allRate.text;
            _allRateFx == null
                ? _rateFx.remove(r.id)
                : _rateFx[r.id] = (_allRateFx!, _pkr(_allRate.text));
          }
          if (_allCost.text.trim().isNotEmpty) {
            _cost[r.id]!.text = _allCost.text;
            _allCostFx == null
                ? _costFx.remove(r.id)
                : _costFx[r.id] = (_allCostFx!, _pkr(_allCost.text));
          }
          if (_allVendor.isNotEmpty) _vendor[r.id] = _allVendor;
        }
      });

  Future<void> _submit(List<PostingRow> ok) async {
    setState(() => _tried = true);
    if (ok.isEmpty || _sending) return;
    if (TravelDatesEditor.problem(_departure, _return) != null) return;
    final ask = PostingRequest(
      [for (final r in ok) r.id],
      _agentId,
      {for (final r in ok) r.id: _pkr(_rate[r.id]!.text)},
      {
        for (final r in ok)
          if ((_vendor[r.id] ?? '').isNotEmpty)
            r.id: (vendorId: _vendor[r.id]!, costPkr: _pkr(_cost[r.id]!.text)),
      },
      departure: _departure,
      returnDate: _return,
      description: _description.text.trim(),
      // Kept only where the rupees were not changed afterwards.
      rateFx: {
        for (final r in ok)
          if (_rateFx[r.id] case (final fx, final pkr)
              when pkr == _pkr(_rate[r.id]!.text))
            r.id: fx,
      },
      costFx: {
        for (final r in ok)
          if (_costFx[r.id] case (final fx, final pkr)
              when pkr == _pkr(_cost[r.id]!.text) &&
                  (_vendor[r.id] ?? '').isNotEmpty)
            r.id: fx,
      },
    );
    final post = widget.post;
    if (post == null) return Navigator.pop(context, (ask, null));
    setState(() {
      _sending = true;
      _refused = '';
    });
    try {
      final r = await post(ask);
      if (mounted) Navigator.pop(context, (ask, r));
    } catch (e) {
      // Any failure gives the window back, never a button that says
      // Posting for ever.
      if (!mounted) return;
      setState(() {
        _sending = false;
        _refused = '${e is PostingFailure ? e.message : 'That did not work. '
            'Try again.'} Everything typed is still here.';
      });
    }
  }

  /// Something typed here that Cancel would lose.
  bool get _typed =>
      _description.text.trim().isNotEmpty ||
      widget.rows.any((r) =>
          _rate[r.id]!.text != (r.salePkr > 0 ? '${r.salePkr}' : '') ||
          _cost[r.id]!.text != (r.costPkr > 0 ? '${r.costPkr}' : ''));

  Future<void> _leave() async {
    if (_typed) {
      final yes = await confirmDialog(context,
          title: 'Close without posting?',
          message: 'What is typed in this window is lost.',
          confirmLabel: 'Close without posting');
      if (!yes || !mounted) return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final ok = [
      for (final r in rows)
        if (_why(r).isEmpty) r,
    ];
    final postable = rows.where((r) => !r.failed).length;
    final total = ok.fold<num>(0, (a, r) => a + _pkr(_rate[r.id]!.text));
    final cost = ok.fold<num>(0, (a, r) => a + _pkr(_cost[r.id]!.text));
    final nameKey = widget.board.fields.first.key;
    final second = widget.board.fields.length > 1
        ? widget.board.fields[1].key
        : nameKey;
    final third = widget.board.fields
        .where((f) => f.required && f.key != nameKey && f.key != second)
        .map((f) => f.key)
        .firstOrNull;
    final money = [const RupeeInput()];
    Widget stat(String label, String value, {Color? color, String? k}) =>
        Padding(
          padding: const EdgeInsets.only(right: AppSpace.lg),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label.toUpperCase(),
                    style: AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontSize: 10.5, letterSpacing: 0.6)),
                Text(value,
                    key: k == null ? null : ValueKey(k),
                    style: AppType.body().copyWith(
                        fontWeight: FontWeight.w800,
                        color: color ?? cc.textPrimary)),
              ]),
        );
    return Dialog(
      insetPadding:
          const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 880),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The head (the words, the account and the "for all"
              // boxes) gives way before the rows do: it scrolls once
              // the rows would fall under _rowsLeast, so the rows and
              // the buttons under them keep their place whatever the
              // head holds (release 23 review, major 2).
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  final headMost =
                      max(0.0, box.maxHeight - _rowsLeast - AppSpace.md);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: headMost),
                        child: SingleChildScrollView(
                          key: const ValueKey('post-head'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_b2c ? 'Post to customer account' : 'Post to agent account',
                                  style: AppType.h3().copyWith(fontSize: 20)),
                              const SizedBox(height: 4),
                              Text(
                                  'Choose ${_b2c ? 'the customer' : 'the agent'} and enter the selling rate of each '
                                  '${kPostingServices[widget.board.service]?.toLowerCase() ?? ''} '
                                  'entry. ${_accountsHere(ok)} with a line '
                                  'per entry, and the sale is entered in the ledger.'
                                  '${_costs ? ' A vendor and cost, where entered, post the vendor bill with it.' : ''}',
                                  style: AppType.bodySmall(color: cc.textSecondary)),
                              if (_refused.isNotEmpty)
                                Text(_refused,
                                    key: const ValueKey('post-refused'),
                                    style: AppType.body(color: cc.error)),
                              // Said at the opening, before a rate is typed.
                              if (postable > _most)
                                Text(
                                    'At most $_most rows go in one posting and $postable '
                                    'are ticked here. Close this window and untick '
                                    '${postable - _most}, then post them after these.',
                                    key: const ValueKey('post-most'),
                                    style: AppType.body(color: cc.error)),
                              const SizedBox(height: AppSpace.md),
                              if (widget.board.canPost) ...[
                                SegmentedButton<bool>(
                                  key: const ValueKey('post-party-type'),
                                  showSelectedIcon: false,
                                  segments: const [
                                    ButtonSegment(
                                        value: false,
                                        icon: Icon(Icons.business_outlined, size: 18),
                                        label: Text('B2B · Travel agent')),
                                    ButtonSegment(
                                        value: true,
                                        icon: Icon(Icons.person_outline, size: 18),
                                        label: Text('B2C · Cash sale / customer')),
                                  ],
                                  selected: {_b2c},
                                  onSelectionChanged: (v) => setState(() {
                                    _b2c = v.first;
                                    _agentId = '';
                                  }),
                                ),
                                const SizedBox(height: AppSpace.sm),
                              ],
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                crossAxisAlignment: WrapCrossAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 300,
                                    child: SearchPickerField(
                                      key: ValueKey('post-agent-$_b2c'),
                                      label: _b2c ? 'Customer *' : 'Agent *',
                                      hint: _b2c ? 'Choose a customer' : 'Choose an agent',
                                      icon: _b2c
                                          ? Icons.person_outline
                                          : Icons.business_outlined,
                                      value: _agentId,
                                      addLabel: _b2c ? 'Add new customer…' : null,
                                      errorText: _tried &&
                                              rows.any((r) => _agentOf(r).isEmpty)
                                          ? (_b2c ? 'Choose the customer' : 'Choose the agent')
                                          : null,
                                      options: [
                                        for (final a in _b2c ? _customers : widget.board.agents)
                                          PickOption(a.id, a.name,
                                              subtitle: a.code,
                                              tag: _b2c ? 'Customer' : 'Travel agent'),
                                      ],
                                      onChanged: (v) async {
                                        if (v == kPickerAddNew) {
                                          final made = await _add('customer');
                                          if (made != null) setState(() => _agentId = made.id);
                                          return;
                                        }
                                        setState(() => _agentId = v);
                                      },
                                    ),
                                  ),
                                  SizedBox(
                                    width: 380,
                                    child: FxConvert(
                                        what: 'Rate',
                                        pkr: _allRate,
                                        onChanged: (fx) => _allRateFx = fx),
                                  ),
                                  SizedBox(
                                    width: 150,
                                    child: TextField(
                                      key: const ValueKey('post-rate-all'),
                                      controller: _allRate,
                                      inputFormatters: money,
                                      decoration: const InputDecoration(
                                          isDense: true, labelText: 'Rate for all (PKR)'),
                                      onSubmitted: (_) => _applyAll(),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              // The cost has a line of its own under the selling rate.
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                crossAxisAlignment: WrapCrossAlignment.start,
                                children: [
                                  if (_costs) ...[
                                    SizedBox(
                                      width: 260,
                                      child: SearchPickerField(
                                        key: const ValueKey('post-vendor-all'),
                                        label: 'Vendor for all',
                                        hint: 'Choose a vendor',
                                        icon: Icons.storefront_outlined,
                                        value: _allVendor,
                                        addLabel: 'Add new vendor…',
                                        options: [
                                          for (final a in _vendors)
                                            PickOption(a.id, a.name,
                                                subtitle: a.code, tag: 'Vendor'),
                                        ],
                                        onChanged: (v) =>
                                            _pickVendor(v, (id) => _allVendor = id),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 380,
                                      child: FxConvert(
                                          what: 'Cost',
                                          pkr: _allCost,
                                          onChanged: (fx) => _allCostFx = fx),
                                    ),
                                    SizedBox(
                                      width: 150,
                                      child: TextField(
                                        key: const ValueKey('post-cost-all'),
                                        controller: _allCost,
                                        inputFormatters: money,
                                        decoration: const InputDecoration(
                                            isDense: true, labelText: 'Cost for all (PKR)'),
                                        onSubmitted: (_) => _applyAll(),
                                      ),
                                    ),
                                  ],
                                  OutlinedButton.icon(
                                    key: const ValueKey('post-apply-all'),
                                    onPressed: _applyAll,
                                    icon: const Icon(Icons.copy_all_outlined, size: 18),
                                    label: const Text('Apply to all rows'),
                                  ),
                                ],
                              ),
                              if (widget.board.service == 'visa') ...[
                                const SizedBox(height: AppSpace.sm),
                                Container(
                                  key: const ValueKey('post-travel-dates'),
                                  padding: const EdgeInsets.all(AppSpace.sm),
                                  decoration: BoxDecoration(
                                    color: cc.mist,
                                    borderRadius: BorderRadius.circular(AppRadius.sm),
                                    border: Border.all(color: cc.line),
                                  ),
                                  child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(children: [
                                          Text('TRAVELLING DATES',
                                              style: AppType.bodySmall(
                                                      color: cc.textSecondary)
                                                  .copyWith(
                                                      fontSize: 10.5, letterSpacing: 0.6)),
                                          if (_departure.isEmpty || _return.isEmpty) ...[
                                            const SizedBox(width: 10),
                                            MissingTravelDatesBadge(
                                                key: const ValueKey('post-no-dates-alert'),
                                                incomplete:
                                                    _departure.isEmpty != _return.isEmpty),
                                          ],
                                        ]),
                                        const SizedBox(height: AppSpace.xs),
                                        TravelDatesEditor(
                                          departure: _departure,
                                          returnDate: _return,
                                          onChanged: (d, r) => setState(() {
                                            _departure = d;
                                            _return = r;
                                          }),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                            _departure.isEmpty && _return.isEmpty
                                                ? 'These visas will show under Missing '
                                                    'Travel Dates until dates are added.'
                                                : 'Saved on each visa posted here and shown '
                                                    'in Visa Travel & Return Tracking. They '
                                                    'can be changed later there.',
                                            key: const ValueKey('post-travel-note'),
                                            style: AppType.bodySmall(
                                                color: _departure.isEmpty && _return.isEmpty
                                                    ? cc.warning
                                                    : cc.textTertiary)),
                                      ]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                              border: Border.all(color: cc.line),
                              borderRadius: BorderRadius.circular(AppRadius.sm)),
                          child: ListView.separated(
                            cacheExtent: 1200,
                            itemCount: rows.length,
                            separatorBuilder: (_, _) =>
                                Divider(height: 1, color: cc.line),
                            itemBuilder: (context, i) {
                              final r = rows[i];
                              final why = _why(r);
                              return Container(
                                color: why.isNotEmpty && _tried
                                    ? cc.error.withValues(alpha: 0.06)
                                    : null,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                child: Row(children: [
                                  Expanded(
                                    flex: 5,
                                    child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(r.text(nameKey),
                                              overflow: TextOverflow.ellipsis,
                                              style: AppType.body().copyWith(
                                                  fontWeight: FontWeight.w600)),
                                          Text(
                                              [
                                                r.text(second),
                                                if (third != null) r.text(third),
                                              ].where((x) => x.isNotEmpty).join(' · '),
                                              overflow: TextOverflow.ellipsis,
                                              style: AppType.bodySmall(
                                                  color: cc.textSecondary)),
                                          if (widget.board.ceoAmounts)
                                            Text(
                                                r.voidRefund
                                                    ? '${r.ticketStatus == 'void' ? 'Void' : 'Refund'} · '
                                                        'Refund from airline ${moneyPkr(r.airlineRefundPkr)} · '
                                                        'Refund to customer ${moneyPkr(r.refundToCustomerPkr)}'
                                                    : 'Cost ${moneyPkr(r.importedCostPkr > 0 ? r.importedCostPkr : r.costPkr)}'
                                                        '${r.sellingPending ? ' · Selling pending — add margin or selling amount' : ''}',
                                                key: ValueKey('post-ceo-${r.id}'),
                                                overflow: TextOverflow.ellipsis,
                                                style: AppType.bodySmall(
                                                    color: cc.textSecondary)),
                                          if (r.missing.isNotEmpty)
                                            Text(
                                                'To fill in later: '
                                                '${r.missing.join(', ')}',
                                                key: ValueKey('post-later-${r.id}'),
                                                overflow: TextOverflow.ellipsis,
                                                style: AppType.bodySmall(
                                                    color: cc.warning)),
                                          if (why.isNotEmpty)
                                            Text(why,
                                                key: ValueKey('post-why-${r.id}'),
                                                style: AppType.bodySmall(
                                                        color: cc.error)
                                                    .copyWith(
                                                        fontWeight: FontWeight.w600)),
                                        ]),
                                  ),
                                  SizedBox(
                                    width: 130,
                                    child: TextField(
                                      key: ValueKey('post-rate-${r.id}'),
                                      controller: _rate[r.id],
                                      inputFormatters: money,
                                      textAlign: TextAlign.right,
                                      textInputAction: TextInputAction.next,
                                      decoration: InputDecoration(
                                          isDense: true,
                                          labelText: r.voidRefund ? 'Refund to customer (PKR)' : widget.board.ceoAmounts ? 'Selling amount (PKR)' : 'Rate (PKR)',
                                          errorText: _tried &&
                                                  _pkr(_rate[r.id]!.text) <= 0
                                              ? 'Required'
                                              : null),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                  if (widget.board.ceoAmounts &&
                                      !r.voidRefund) ...[
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 110,
                                      child: TextField(
                                        key: ValueKey('post-margin-${r.id}'),
                                        controller: _margin[r.id],
                                        inputFormatters: money,
                                        textAlign: TextAlign.right,
                                        textInputAction: TextInputAction.next,
                                        decoration: const InputDecoration(
                                            isDense: true,
                                            labelText: 'Margin (PKR)'),
                                        onChanged: (v) => setState(() {
                                          final m = _pkr(v);
                                          final c = _pkr(_cost[r.id]!.text);
                                          if (m > 0 && c > 0) {
                                            _rate[r.id]!.text = '${c + m}';
                                          }
                                        }),
                                      ),
                                    ),
                                  ],
                                  if (_costs) ...[
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 220,
                                      child: SearchPickerField(
                                        key: ValueKey('post-vendor-${r.id}'),
                                        label: 'Vendor',
                                        hint: 'Choose a vendor',
                                        icon: Icons.storefront_outlined,
                                        value: _vendor[r.id] ?? '',
                                        noneLabel: 'No vendor yet',
                                        addLabel: 'Add new vendor…',
                                        options: [
                                          for (final a in _vendors)
                                            PickOption(a.id, a.name,
                                                subtitle: a.code, tag: 'Vendor'),
                                        ],
                                        onChanged: (v) => _pickVendor(
                                            v, (id) => _vendor[r.id] = id),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 120,
                                      child: TextField(
                                        key: ValueKey('post-cost-${r.id}'),
                                        controller: _cost[r.id],
                                        inputFormatters: money,
                                        textAlign: TextAlign.right,
                                        textInputAction: TextInputAction.next,
                                        decoration: InputDecoration(
                                            isDense: true, labelText: r.voidRefund ? 'Refund from airline (PKR)' : widget.board.ceoAmounts ? 'Cost amount (PKR)' : 'Cost (PKR)'),
                                        onChanged: (_) => setState(() {}),
                                      ),
                                    ),
                                  ],
                                ]),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  );
                }),
              ),
              const SizedBox(height: AppSpace.sm),
              // One long row, the whole width of the popup (owner,
              // 21 Dec): extra information about this invoice, so it
              // is not only the names that go. Optional.
              SizedBox(
                width: double.infinity,
                child: TextField(
                  key: const ValueKey('post-description'),
                  controller: _description,
                  minLines: 1,
                  maxLines: 1,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    labelText: 'Description (optional)',
                    hintText: 'Extra information about this invoice — '
                        'shown on the invoice and statement',
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                Wrap(runSpacing: 8, children: [
                stat('Selected', '${rows.length}'),
                stat('Ready', '${ok.length}',
                    color: cc.success, k: 'post-ready'),
                stat('Held back', '${rows.length - ok.length}',
                    color: rows.length == ok.length ? null : cc.error,
                    k: 'post-held'),
                stat('Currency', 'PKR'),
                stat('Total to post', moneyPkr(total), k: 'post-total'),
                if (_costs) ...[
                  stat('Vendor cost', moneyPkr(cost)),
                  if (widget.showProfit)
                    stat('Profit', moneyPkr(total - cost),
                        color: total - cost < 0 ? cc.error : cc.success),
                ],
                ]),
                Row(mainAxisSize: MainAxisSize.min, children: [
                TextButton(
                    onPressed: _sending ? null : _leave,
                    child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const ValueKey('post-confirm'),
                  onPressed: _sending || ok.length > _most
                      ? null
                      : () => _submit(ok),
                  icon: const Icon(Icons.point_of_sale_outlined, size: 18),
                  label: Text(_sending
                      ? 'Posting ${ok.length}…'
                      : ok.length == rows.length
                          ? 'Post ${ok.length} to ${_b2c ? 'customer' : 'agent'} account'
                          : 'Post the ${ok.length} ready'),
                ),
                ]),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// The counters of the Unposted Entries Center: every service this
/// login may open, with what still stands between its rows and the
/// agent's account. Tapping a service opens its unposted list.
class UnpostedCounters extends StatelessWidget {
  const UnpostedCounters(
      {super.key,
      required this.summary,
      this.selected,
      this.onOpen,
      this.compact = false});

  /// Compact: the total, then only what needs attention. A row of
  /// zeros says nothing.
  final bool compact;
  final PostingSummary summary;
  final String? selected;
  final void Function(String service)? onOpen;

  @override
  Widget build(BuildContext context) {
    final a = summary.all;
    Widget pill(String label, num n, Color color, {String? k}) => Container(
          key: k == null ? null : ValueKey(k),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
              color: color.withValues(alpha: n > 0 ? 0.10 : 0.04),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                  color: color.withValues(alpha: n > 0 ? 0.45 : 0.15))),
          child: Text('$label  $n',
              style: AppType.bodySmall(
                      color: n > 0 ? color : cc.textTertiary)
                  .copyWith(fontWeight: FontWeight.w700)),
        );
    if (compact) {
      final issues = [
        ('Ready for posting', a.ready, cc.info),
        ('Agent missing', a.noAgent, cc.warning),
        ('Rate missing', a.noRate, cc.warning),
        ('Details incomplete', a.incomplete, cc.warning),
        ('Vendor not entered', a.noVendor, cc.warning),
        ('Validation errors', a.invalid, cc.error),
        ('Posting failed', a.failed, cc.error),
      ];
      return Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            pill('UNPOSTED ENTRIES', a.unposted,
                a.unposted > 0 ? cc.error : cc.success,
                k: 'unposted-total'),
            for (final (label, n, color) in issues)
              if (n > 0) pill(label, n, color),
            for (final e in summary.labels.entries)
              if (e.key != selected &&
                  (summary.services[e.key]?.unposted ?? 0) > 0)
                ActionChip(
                  key: ValueKey('unposted-${e.key}'),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: cc.error),
                  label: Text(
                      '${e.value}: ${summary.services[e.key]!.unposted} '
                      'not posted',
                      style: AppType.bodySmall(color: cc.error)
                          .copyWith(fontWeight: FontWeight.w700)),
                  onPressed: onOpen == null ? null : () => onOpen!(e.key),
                ),
            if (a.unposted == 0)
              Text('Everything imported has been posted.',
                  style: AppType.bodySmall(color: cc.textSecondary)),
          ]);
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            pill('UNPOSTED ENTRIES', a.unposted, cc.error,
                k: 'unposted-total'),
            pill('Ready for posting', a.ready, cc.info),
            pill('Agent missing', a.noAgent, cc.warning),
            pill('Rate missing', a.noRate, cc.warning),
            pill('Details incomplete', a.incomplete, cc.warning),
            pill('Vendor not entered', a.noVendor, cc.warning),
            pill('Validation errors', a.invalid, cc.error),
            pill('Posting failed', a.failed, cc.error),
            pill('Posted', a.posted, cc.success),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in summary.labels.entries)
              ActionChip(
                key: ValueKey('unposted-${e.key}'),
                backgroundColor: selected == e.key ? cc.ink50 : null,
                side: BorderSide(
                    color: (summary.services[e.key]?.unposted ?? 0) > 0
                        ? cc.error
                        : cc.line),
                label: Text(
                    '${e.value}: '
                    '${summary.services[e.key]?.unposted ?? 0} not posted',
                    style: AppType.bodySmall(
                            color:
                                (summary.services[e.key]?.unposted ?? 0) > 0
                                    ? cc.error
                                    : cc.textSecondary)
                        .copyWith(fontWeight: FontWeight.w700)),
                onPressed: onOpen == null ? null : () => onOpen!(e.key),
              ),
          ]),
        ]);
  }
}

/// Money as it is pasted: "Rs. 45,000", "PKR 45,000/-". The words go
/// with their own full stop, so the stop never becomes a decimal point.
class RupeeInput extends TextInputFormatter {
  const RupeeInput();
  @override
  TextEditingValue formatEditUpdate(TextEditingValue a, TextEditingValue b) {
    final t = b.text
        .replaceAll(RegExp(r'[A-Za-z]+\.?\s*'), '')
        .replaceAll(RegExp(r'[^0-9,.]'), '');
    if (t == b.text) return b;
    return TextEditingValue(
        text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}
