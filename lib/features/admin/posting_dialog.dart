/// Post to agent account: the agent, the rate of every ticked row and,
/// where there is one, its vendor and cost are entered here, checked,
/// totalled, and sent in one posting. A row that is not complete is
/// named with its reason and held back; the others post.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/sale_agent.dart' show kOfficeSaleLabel, saleAgentKey;
import '../../data/service_posting.dart';
import '../../core/utils/format.dart';
import 'travel_dates_editor.dart';
import 'widgets/fx_convert.dart';

/// What the dialog hands back to be posted.
class PostingRequest {
  const PostingRequest(this.ids, this.agentId, this.rates, this.costs,
      {this.departure = '',
      this.returnDate = '',
      this.rateFx = const {},
      this.costFx = const {},
      this.saleAgent});

  /// Whom the invoices count for in Sales performance (owner, 19 Dec
  /// 2026): a sale agent's address, or '' for "No sale agent (office
  /// sale)". Null: each invoice counts for the sale agent the CEO linked
  /// to its own account (rows going to several accounts at once).
  final String? saleAgent;

  /// Rows priced in another currency: what was typed and the ROE used.
  final Map<String, PostingFx> rateFx;
  final Map<String, PostingFx> costFx;

  /// Optional travel dates for the ticked visas, `YYYY-MM-DD` or ''.
  final String departure;
  final String returnDate;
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
      this.showProfit = false,
      this.addParty = createPostingParty});

  /// Profit under the rows: the CEO only.
  final bool showProfit;

  /// Adds a vendor or customer without leaving the posting.
  final PostingPartyCreator addParty;
  final PostingBoard board;
  final List<PostingRow> rows;

  @override
  State<PostToAccountDialog> createState() => _State();
}

class _State extends State<PostToAccountDialog> {
  late final Map<String, TextEditingController> _rate = {
    for (final r in widget.rows)
      r.id: TextEditingController(text: r.salePkr > 0 ? '${r.salePkr}' : ''),
  };
  late final Map<String, TextEditingController> _cost = {
    for (final r in widget.rows)
      r.id: TextEditingController(text: r.costPkr > 0 ? '${r.costPkr}' : ''),
  };
  late final Map<String, String> _vendor = {
    for (final r in widget.rows) r.id: r.costVendorId,
  };
  // Optional, visas only: posting never waits on them.
  bool _travelOpen = false;
  String _departure = '';
  String _return = '';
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

  /// The sale agent of this posting: null while nobody is chosen (Post
  /// then asks), '' for the office's own sale, a sale agent's address,
  /// or [_eachLinked]. It starts on the sale agent the CEO linked to the
  /// account, and follows the account until changed by hand.
  String? _saleAgent;
  bool _saleTouched = false;
  static const _eachLinked = '__each__';

  bool get _costs => widget.board.canPost;

  /// The accounts the ticked rows go to: the one chosen, or each row's own.
  Set<String> get _partiesInPlay => {
        for (final r in widget.rows)
          if (_agentOf(r).isNotEmpty) _agentOf(r),
      };

  /// The sale agent the CEO linked to account [id], when that person is
  /// a sale agent today (on the board's list); '' otherwise.
  String _linkOf(String id) {
    PostingAgent? party;
    for (final a in [...widget.board.agents, ..._customers]) {
      if (a.id == id) party = a;
    }
    final link = saleAgentKey(party?.salesAgent);
    return link.isNotEmpty &&
            widget.board.saleAgents.any((s) => s.email == link)
        ? link
        : '';
  }

  /// What the Sale agent box starts on (owner, 19 Dec 2026): the linked
  /// sale agent of the account; for several accounts, each one's own
  /// when every one has one; otherwise nothing, and Post asks.
  String? _prefill() {
    final parties = _partiesInPlay;
    if (parties.isEmpty) return null;
    final links = {for (final p in parties) _linkOf(p)};
    if (links.contains('')) return null;
    return links.length == 1 ? links.first : _eachLinked;
  }

  /// "Each agent's linked sale agent" is a choice only when the ticked
  /// rows go to several accounts and every one of them has a linked sale
  /// agent. Otherwise an account without one would be posted with no
  /// answer, which Post must ask for (owner, 19 Dec 2026).
  bool get _eachLinkedOffered {
    final parties = _partiesInPlay;
    return parties.length > 1 && parties.every((p) => _linkOf(p).isNotEmpty);
  }

  /// Call inside setState when the account changes.
  void _refill() {
    if (_saleAgent == _eachLinked && !_eachLinkedOffered) {
      _saleTouched = false;
    }
    if (!_saleTouched) _saleAgent = _prefill();
  }

  bool get _needSaleAgent =>
      widget.board.canPost &&
      (_saleAgent == null ||
          (_saleAgent == _eachLinked && !_eachLinkedOffered));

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
    final agents = {for (final r in widget.rows) r.agentId};
    if (agents.length == 1) _agentId = agents.first;
    _saleAgent = _prefill();
  }

  @override
  void dispose() {
    for (final c in [..._rate.values, ..._cost.values, _allRate, _allCost]) {
      c.dispose();
    }
    super.dispose();
  }

  String _agentOf(PostingRow r) =>
      _agentId.isNotEmpty ? _agentId : (_b2c ? '' : r.agentId);

  /// Why this row would be held back; '' when it can post.
  String _why(PostingRow r) {
    final out = <String>[
      if (r.failed) 'Validation required',
      if (_agentOf(r).isEmpty)
        _b2c ? 'Customer not selected' : 'Agent not selected',
      if (_pkr(_rate[r.id]!.text) <= 0) 'Rate required',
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

  void _submit(List<PostingRow> ok) {
    setState(() => _tried = true);
    if (ok.isEmpty) return;
    if (_needSaleAgent) return;
    if (TravelDatesEditor.problem(_departure, _return) != null) return;
    Navigator.pop(
        context,
        PostingRequest(
          [for (final r in ok) r.id],
          _agentId,
          {for (final r in ok) r.id: _pkr(_rate[r.id]!.text)},
          {
            for (final r in ok)
              if ((_vendor[r.id] ?? '').isNotEmpty)
                r.id: (
                  vendorId: _vendor[r.id]!,
                  costPkr: _pkr(_cost[r.id]!.text)
                ),
          },
          departure: _departure,
          returnDate: _return,
          saleAgent: !widget.board.canPost || _saleAgent == _eachLinked
              ? null
              : _saleAgent,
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
        ));
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final ok = [
      for (final r in rows)
        if (_why(r).isEmpty) r,
    ];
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
    final money = [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))];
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
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_b2c ? 'Post to customer account' : 'Post to agent account',
                  style: AppType.h3().copyWith(fontSize: 20)),
              const SizedBox(height: 4),
              Text(
                  'Choose ${_b2c ? 'the customer' : 'the agent'} and enter the selling rate of each '
                  '${kPostingServices[widget.board.service]?.toLowerCase() ?? ''} '
                  'entry. One invoice is raised for ${_b2c ? 'the customer' : 'the agent'} with a line '
                  'per entry, and the sale is entered in the ledger.'
                  '${_costs ? ' A vendor and cost, where entered, post the vendor bill with it.' : ''}',
                  style: AppType.bodySmall(color: cc.textSecondary)),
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
                    _refill();
                  }),
                ),
                const SizedBox(height: AppSpace.sm),
              ],
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.start,
                children: [
                  DropdownMenu<String>(
                    key: ValueKey('post-agent-$_b2c-$_agentId-${_customers.length}'),
                    width: 280,
                    enableFilter: true,
                    requestFocusOnTap: true,
                    initialSelection: _agentId.isEmpty ? null : _agentId,
                    label: Text(_b2c ? 'Customer *' : 'Agent *'),
                    hintText: 'Type a name or code',
                    errorText: _tried &&
                            rows.any((r) => _agentOf(r).isEmpty)
                        ? (_b2c ? 'Choose the customer' : 'Choose the agent')
                        : null,
                    onSelected: (v) async {
                      if (v == _addNew) {
                        final made = await _add('customer');
                        if (made != null) {
                          setState(() {
                            _agentId = made.id;
                            _refill();
                          });
                        }
                        return;
                      }
                      setState(() {
                        _agentId = v ?? '';
                        _refill();
                      });
                    },
                    dropdownMenuEntries: [
                      if (_b2c)
                        const DropdownMenuEntry(
                            value: _addNew,
                            label: 'Add new customer…',
                            leadingIcon: Icon(Icons.add, size: 18)),
                      for (final a
                          in _b2c ? _customers : widget.board.agents)
                        DropdownMenuEntry(value: a.id, label: a.label),
                    ],
                  ),
                  // Owner, 19 Dec 2026: every selling entry names its
                  // sale agent; the Accounts login that posts is never
                  // credited by default.
                  if (widget.board.canPost)
                    KeyedSubtree(
                      key: const ValueKey('post-sale-agent'),
                      child: DropdownMenu<String>(
                        key: ValueKey('post-sale-agent-$_saleAgent-'
                            '$_eachLinkedOffered'),
                        width: 280,
                        enableFilter: true,
                        requestFocusOnTap: true,
                        initialSelection: _saleAgent,
                        label: const Text('Sale agent *'),
                        hintText: 'Type a name',
                        helperText:
                            "Counts in this sale agent's Sales performance.",
                        errorText: _tried && _needSaleAgent
                            ? 'Choose the sale agent, or '
                                '"$kOfficeSaleLabel"'
                            : null,
                        onSelected: (v) => setState(() {
                          _saleAgent = v;
                          _saleTouched = v != null;
                        }),
                        dropdownMenuEntries: [
                          // Rows already allocated to several agents,
                          // each with a linked sale agent.
                          if (_eachLinkedOffered)
                            const DropdownMenuEntry(
                                value: _eachLinked,
                                label: "Each agent's linked sale agent"),
                          for (final a in widget.board.saleAgents)
                            DropdownMenuEntry(value: a.email, label: a.name),
                          const DropdownMenuEntry(
                              value: '', label: kOfficeSaleLabel),
                        ],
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
                    DropdownMenu<String>(
                      key: ValueKey('post-vendor-all-$_allVendor-${_vendors.length}'),
                      width: 240,
                      enableFilter: true,
                      requestFocusOnTap: true,
                      initialSelection: _allVendor.isEmpty ? null : _allVendor,
                      label: const Text('Vendor for all'),
                      hintText: 'Type a name or code',
                      onSelected: (v) =>
                          _pickVendor(v, (id) => _allVendor = id),
                      dropdownMenuEntries: [
                        const DropdownMenuEntry(
                            value: _addNew,
                            label: 'Add new vendor…',
                            leadingIcon: Icon(Icons.add, size: 18)),
                        for (final a in _vendors)
                          DropdownMenuEntry(value: a.id, label: a.label),
                      ],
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
                if (!_travelOpen)
                  TextButton.icon(
                    key: const ValueKey('post-add-travel'),
                    onPressed: () => setState(() => _travelOpen = true),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Travel Dates'),
                  )
                else ...[
                  Text('TRAVEL INFORMATION (OPTIONAL)',
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(fontSize: 10.5, letterSpacing: 0.6)),
                  const SizedBox(height: AppSpace.xs),
                  TravelDatesEditor(
                    departure: _departure,
                    returnDate: _return,
                    onChanged: (d, r) => setState(() {
                      _departure = d;
                      _return = r;
                    }),
                  ),
                  Text(
                      'Saved on each visa posted here. They can be added '
                      'or changed later in Visa Travel & Return Tracking.',
                      style: AppType.bodySmall(color: cc.textTertiary)),
                ],
              ],
              const SizedBox(height: AppSpace.md),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                      border: Border.all(color: cc.line),
                      borderRadius: BorderRadius.circular(AppRadius.sm)),
                  child: ListView.separated(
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
                                  labelText: 'Rate (PKR)',
                                  errorText: _tried &&
                                          _pkr(_rate[r.id]!.text) <= 0
                                      ? 'Required'
                                      : null),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          if (_costs) ...[
                            const SizedBox(width: 8),
                            DropdownMenu<String>(
                              key: ValueKey(
                                  'post-vendor-${r.id}-${_vendor[r.id]}-${_vendors.length}'),
                              width: 210,
                              enableFilter: true,
                              requestFocusOnTap: true,
                              initialSelection: (_vendor[r.id] ?? '').isEmpty
                                  ? null
                                  : _vendor[r.id],
                              label: const Text('Vendor'),
                              inputDecorationTheme:
                                  const InputDecorationTheme(isDense: true),
                              onSelected: (v) => _pickVendor(
                                  v, (id) => _vendor[r.id] = id),
                              dropdownMenuEntries: [
                                const DropdownMenuEntry(
                                    value: '', label: 'No vendor yet'),
                                const DropdownMenuEntry(
                                    value: _addNew,
                                    label: 'Add new vendor…',
                                    leadingIcon: Icon(Icons.add, size: 18)),
                                for (final a in _vendors)
                                  DropdownMenuEntry(
                                      value: a.id, label: a.label),
                              ],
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
                                decoration: const InputDecoration(
                                    isDense: true, labelText: 'Cost (PKR)'),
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
              const SizedBox(height: AppSpace.md),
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
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const ValueKey('post-confirm'),
                  onPressed: () => _submit(ok),
                  icon: const Icon(Icons.point_of_sale_outlined, size: 18),
                  label: Text(ok.length == rows.length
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
