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
import '../../data/service_posting.dart';
import '../../core/utils/format.dart';
import 'travel_dates_editor.dart';
import 'widgets/missing_travel_dates_alert.dart';
import 'widgets/fx_convert.dart';
import 'widgets/search_picker.dart';

/// What the dialog hands back to be posted.
class PostingRequest {
  const PostingRequest(this.ids, this.agentId, this.rates, this.costs,
      {this.departure = '',
      this.returnDate = '',
      this.datesOver = const [],
      this.description = '',
      this.rateFx = const {},
      this.costFx = const {}});

  /// Rows priced in another currency: what was typed and the ROE used.
  final Map<String, PostingFx> rateFx;
  final Map<String, PostingFx> costFx;

  /// Optional travel dates for the ticked visas, `YYYY-MM-DD` or '' for
  /// one that was not changed here. They fill what is empty; those named
  /// in [datesOver] go on every visa, also where it has its own.
  final String departure;
  final String returnDate;
  final List<String> datesOver;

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
  // Visas only, always shown: posting never waits on them, but the
  // dates are how Visa Travel Tracking knows who goes and returns.
  // Prefilled when every ticked row already carries the same dates.
  late final String _sharedDeparture = _shared((r) => r.shown('travelDate'));
  late final String _sharedReturn = _shared((r) => r.shown('returnDate'));
  late String _departure = _sharedDeparture;
  late String _return = _sharedReturn;

  /// The dates picked go on every ticked visa, also on those that have
  /// their own.
  bool _onAll = false;

  /// The date [box] says is for every ticked visa: they had [shared] alike
  /// and it was changed here, or the user said so.
  bool _over(String box, String shared) =>
      box != shared && (shared.isNotEmpty || (_onAll && box.isNotEmpty));

  /// What a visa whose own date is [own] has once it is posted: a date
  /// picked here fills an empty one, and replaces it only by [_over].
  String _after(String own, String box, String shared) =>
      _over(box, shared) || (own.isEmpty && box != shared) ? box : own;

  /// What every ticked row says alike; '' when they differ.
  String _shared(String Function(PostingRow r) of) {
    final values = {for (final r in widget.rows) of(r)};
    return values.length == 1 ? values.first : '';
  }

  /// Rows that came back from one invoice still have its Description.
  late final _description =
      TextEditingController(text: _shared((r) => r.description));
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
    if (agents.length == 1) _agentId = agents.first;
  }

  @override
  void dispose() {
    for (final c in [..._rate.values, ..._cost.values, _allRate, _allCost, _description]) {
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
          departure: _departure == _sharedDeparture ? '' : _departure,
          returnDate: _return == _sharedReturn ? '' : _return,
          datesOver: [
            if (_over(_departure, _sharedDeparture)) 'departure',
            if (_over(_return, _sharedReturn)) 'return',
          ],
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
        ));
  }

  @override
  Widget build(BuildContext context) {
    // On a phone the window is the whole screen: the boxes and the entries
    // scroll as one page over a Post button that stays.
    final phone = MediaQuery.sizeOf(context).width < 700;
    final rows = widget.rows;
    final ok = [
      for (final r in rows)
        if (_why(r).isEmpty) r,
    ];
    final total = ok.fold<num>(0, (a, r) => a + _pkr(_rate[r.id]!.text));
    final cost = ok.fold<num>(0, (a, r) => a + _pkr(_cost[r.id]!.text));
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
    final selected = stat('Selected', '${rows.length}');
    final ready = stat('Ready', '${ok.length}',
        color: cc.success, k: 'post-ready');
    final held = stat('Held back', '${rows.length - ok.length}',
        color: rows.length == ok.length ? null : cc.error, k: 'post-held');
    final currency = stat('Currency', 'PKR');
    final toPost = stat('Total to post', moneyPkr(total), k: 'post-total');
    final costs = [
      if (_costs) ...[
        stat('Vendor cost', moneyPkr(cost)),
        if (widget.showProfit)
          stat('Profit', moneyPkr(total - cost),
              color: total - cost < 0 ? cc.error : cc.success),
      ],
    ];
    final cancel = TextButton(
        onPressed: () => Navigator.pop(context), child: const Text('Cancel'));
    final post = FilledButton.icon(
      key: const ValueKey('post-confirm'),
      onPressed: () => _submit(ok),
      icon: const Icon(Icons.point_of_sale_outlined, size: 18),
      label: Text(ok.length == rows.length
          ? 'Post ${ok.length} to ${_b2c ? 'customer' : 'agent'} account'
          : 'Post the ${ok.length} ready'),
    );
    // One long row, the whole width of the popup (owner, 21 Dec): extra
    // information about this invoice, so it is not only the names that
    // go. Optional.
    final description = SizedBox(
      width: double.infinity,
      child: TextField(
        key: const ValueKey('post-description'),
        controller: _description,
        minLines: 1,
        maxLines: 1,
        maxLength: 500,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          labelText: 'Description (optional)',
          hintText: 'Extra information about this invoice — '
              'shown on the invoice and statement',
          counterText: '',
        ),
      ),
    );
    final frame = BoxDecoration(
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.sm));
    Widget item(BuildContext context, int i) => _entry(rows[i], phone);
    Widget rule(BuildContext context, int i) =>
        Divider(height: 1, color: cc.line);
    if (phone) {
      final wrong = TravelDatesEditor.problem(_departure, _return);
      Widget box(List<Widget> children) => SliverToBoxAdapter(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children));
      return Dialog(
        insetPadding: EdgeInsets.zero,
        // At once over the keyboard, or the box that is typed in would
        // stay behind it.
        insetAnimationDuration: Duration.zero,
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          child: Column(children: [
            Expanded(
              child: CustomScrollView(
                key: const ValueKey('post-page'),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    sliver: SliverMainAxisGroup(slivers: [
                      box(_boxes(phone)),
                      DecoratedSliver(
                        decoration: frame,
                        sliver: SliverList.separated(
                            itemCount: rows.length,
                            separatorBuilder: rule,
                            itemBuilder: item),
                      ),
                      box([
                        const SizedBox(height: AppSpace.md),
                        description,
                        const SizedBox(height: AppSpace.sm),
                        Wrap(
                            runSpacing: 8,
                            children: [selected, currency, ...costs]),
                      ]),
                    ]),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md, vertical: AppSpace.sm),
              decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: cc.line))),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(runSpacing: 4, children: [ready, held, toPost]),
                    // The dates may be scrolled out of sight.
                    if (_tried && wrong != null)
                      Text(wrong,
                          key: const ValueKey('post-dates-wrong'),
                          style: AppType.bodySmall(color: cc.error)
                              .copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: AppSpace.sm),
                    Row(children: [
                      cancel,
                      const SizedBox(width: 8),
                      Expanded(child: post),
                    ]),
                  ]),
            ),
          ]),
        ),
      );
    }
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
              ..._boxes(phone),
              Expanded(
                child: Container(
                  decoration: frame,
                  child: ListView.separated(
                      cacheExtent: 1200,
                      itemCount: rows.length,
                      separatorBuilder: rule,
                      itemBuilder: item),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              description,
              const SizedBox(height: AppSpace.sm),
              Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Wrap(runSpacing: 8, children: [
                      selected, ready, held, currency, toPost, ...costs,
                    ]),
                    Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [cancel, const SizedBox(width: 8), post]),
                  ]),
            ],
          ),
        ),
      ),
    );
  }

  static final _money = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
  ];

  /// Everything over the entries: the account, the boxes that fill every
  /// row and the travelling dates. On a phone each box takes the width.
  List<Widget> _boxes(bool phone) {
    final rows = widget.rows;
    double wide(double width) => phone ? double.infinity : width;
    return [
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
          segments: [
            // On a phone the words need the room of the picture.
            ButtonSegment(
                value: false,
                icon: phone
                    ? null
                    : const Icon(Icons.business_outlined, size: 18),
                label: const Text('B2B · Travel agent')),
            ButtonSegment(
                value: true,
                icon: phone
                    ? null
                    : const Icon(Icons.person_outline, size: 18),
                label: const Text('B2C · Cash sale / customer')),
          ],
          selected: {_b2c},
          onSelectionChanged: (v) => setState(() {
            _b2c = v.first;
            _agentId = '';
          }),
        ),
        SizedBox(height: phone ? AppSpace.md : AppSpace.sm),
      ],
      Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.start,
        children: [
          SizedBox(
            width: wide(300),
            child: SearchPickerField(
              key: ValueKey('post-agent-$_b2c'),
              label: _b2c ? 'Customer *' : 'Agent *',
              hint: _b2c ? 'Choose a customer' : 'Choose an agent',
              icon: _b2c ? Icons.person_outline : Icons.business_outlined,
              value: _agentId,
              addLabel: _b2c ? 'Add new customer…' : null,
              errorText: _tried && rows.any((r) => _agentOf(r).isEmpty)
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
            width: wide(380),
            child: FxConvert(
                what: 'Rate',
                pkr: _allRate,
                stacked: phone,
                onChanged: (fx) => _allRateFx = fx),
          ),
          SizedBox(
            width: wide(150),
            child: TextField(
              key: const ValueKey('post-rate-all'),
              controller: _allRate,
              inputFormatters: _money,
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
              width: wide(260),
              child: SearchPickerField(
                key: const ValueKey('post-vendor-all'),
                label: 'Vendor for all',
                hint: 'Choose a vendor',
                icon: Icons.storefront_outlined,
                value: _allVendor,
                addLabel: 'Add new vendor…',
                options: [
                  for (final a in _vendors)
                    PickOption(a.id, a.name, subtitle: a.code, tag: 'Vendor'),
                ],
                onChanged: (v) => _pickVendor(v, (id) => _allVendor = id),
              ),
            ),
            SizedBox(
              width: wide(380),
              child: FxConvert(
                  what: 'Cost',
                  pkr: _allCost,
                  stacked: phone,
                  onChanged: (fx) => _allCostFx = fx),
            ),
            SizedBox(
              width: wide(150),
              child: TextField(
                key: const ValueKey('post-cost-all'),
                controller: _allCost,
                inputFormatters: _money,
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
        _dates(phone),
      ],
      const SizedBox(height: AppSpace.md),
    ];
  }

  /// The travelling dates of the ticked visas: how many of them have
  /// none, and what becomes of a date picked here.
  Widget _dates(bool phone) {
    final n = widget.rows.length;
    final left = [
      for (final r in widget.rows)
        (
          departure: _after(
              r.shown('travelDate'), _departure, _sharedDeparture),
          returnDate: _after(r.shown('returnDate'), _return, _sharedReturn),
        ),
    ];
    final undated = [
      for (final x in left)
        if (x.departure.isEmpty || x.returnDate.isEmpty) x,
    ];
    final keeping = left
        .where((x) =>
            (_departure.isNotEmpty && x.departure != _departure) ||
            (_return.isNotEmpty && x.returnDate != _return))
        .length;
    final none = _departure.isEmpty && _return.isEmpty;
    final some = undated.isNotEmpty && undated.length < n;
    final one = undated.length == 1;
    final note = some
        ? '${undated.length} of the $n ticked visas ${one ? 'is' : 'are'} '
            'missing travel dates. ${one ? 'It' : 'They'} will show under '
            'Missing Travel Dates until dates are added.'
        : none && undated.isNotEmpty
            ? 'These visas will show under Missing Travel Dates until dates '
                'are added.'
            : none
                ? 'The $n ticked visas have travel dates of their own. They '
                    'stay as they are.'
                : keeping > 0
                    ? 'Filled in only where a date is missing: $keeping of '
                        'the $n ticked visas '
                        '${keeping == 1 ? 'keeps its' : 'keep their'} own.'
                    : 'Saved on each visa posted here and shown in Visa '
                        'Travel & Return Tracking. They can be changed later '
                        'there.';
    final heading = [
      Text('TRAVELLING DATES',
          style: AppType.bodySmall(color: cc.textSecondary)
              .copyWith(fontSize: 10.5, letterSpacing: 0.6)),
      if (undated.isNotEmpty) ...[
        if (!phone) const SizedBox(width: 10),
        MissingTravelDatesBadge(
            key: const ValueKey('post-no-dates-alert'),
            incomplete: undated.every(
                (x) => x.departure.isNotEmpty || x.returnDate.isNotEmpty)),
      ],
    ];
    return Container(
      key: const ValueKey('post-travel-dates'),
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        phone
            ? Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: heading)
            : Row(children: heading),
        SizedBox(height: phone ? AppSpace.sm : AppSpace.xs),
        TravelDatesEditor(
          departure: _departure,
          returnDate: _return,
          halves: phone,
          onChanged: (d, r) => setState(() {
            _departure = d;
            _return = r;
          }),
        ),
        const SizedBox(height: 4),
        Text(note,
            key: const ValueKey('post-travel-note'),
            style: AppType.bodySmall(
                color: some || (none && undated.isNotEmpty)
                    ? cc.warning
                    : cc.textTertiary)),
        if (keeping > 0 || _onAll)
          InkWell(
            key: const ValueKey('post-dates-all'),
            onTap: () => setState(() => _onAll = !_onAll),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Checkbox(
                  value: _onAll,
                  onChanged: (v) => setState(() => _onAll = v ?? false)),
              Flexible(
                child: Text('Put them on all $n ticked visas',
                    style: AppType.bodySmall(color: cc.textPrimary)),
              ),
            ]),
          ),
      ]),
    );
  }

  /// One ticked entry with its rate, its vendor and its cost: beside each
  /// other, on a phone under his name.
  Widget _entry(PostingRow r, bool phone) {
    final fields = widget.board.fields;
    final nameKey = fields.first.key;
    final second = fields.length > 1 ? fields[1].key : nameKey;
    final third = fields
        .where((f) => f.required && f.key != nameKey && f.key != second)
        .map((f) => f.key)
        .firstOrNull;
    final why = _why(r);
    final about = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.text(nameKey),
              overflow: TextOverflow.ellipsis,
              style: AppType.body().copyWith(fontWeight: FontWeight.w600)),
          Text(
              [
                r.text(second),
                if (third != null) r.text(third),
              ].where((x) => x.isNotEmpty).join(' · '),
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall(color: cc.textSecondary)),
          // The last door before he is billed.
          if (r.linkCheck.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(right: phone ? 0 : AppSpace.smd),
              child: Text(r.linkCheck,
                  key: ValueKey('post-check-${r.id}'),
                  style: AppType.bodySmall(color: cc.warning)
                      .copyWith(fontWeight: FontWeight.w600)),
            ),
          if (r.missing.isNotEmpty)
            Text('To fill in later: ${r.missing.join(', ')}',
                key: ValueKey('post-later-${r.id}'),
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.warning)),
          if (why.isNotEmpty)
            Text(why,
                key: ValueKey('post-why-${r.id}'),
                style: AppType.bodySmall(color: cc.error)
                    .copyWith(fontWeight: FontWeight.w600)),
        ]);
    final rate = TextField(
      key: ValueKey('post-rate-${r.id}'),
      controller: _rate[r.id],
      inputFormatters: _money,
      textAlign: TextAlign.right,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
          isDense: true,
          labelText: 'Rate (PKR)',
          errorText: _tried && _pkr(_rate[r.id]!.text) <= 0
              ? 'Required'
              : null),
      onChanged: (_) => setState(() {}),
    );
    final vendor = SearchPickerField(
      key: ValueKey('post-vendor-${r.id}'),
      label: 'Vendor',
      hint: 'Choose a vendor',
      icon: Icons.storefront_outlined,
      value: _vendor[r.id] ?? '',
      noneLabel: 'No vendor yet',
      addLabel: 'Add new vendor…',
      options: [
        for (final a in _vendors)
          PickOption(a.id, a.name, subtitle: a.code, tag: 'Vendor'),
      ],
      onChanged: (v) => _pickVendor(v, (id) => _vendor[r.id] = id),
    );
    final cost = TextField(
      key: ValueKey('post-cost-${r.id}'),
      controller: _cost[r.id],
      inputFormatters: _money,
      textAlign: TextAlign.right,
      textInputAction: TextInputAction.next,
      decoration:
          const InputDecoration(isDense: true, labelText: 'Cost (PKR)'),
      onChanged: (_) => setState(() {}),
    );
    return Container(
      color: why.isNotEmpty && _tried
          ? cc.error.withValues(alpha: 0.06)
          : null,
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: phone ? 10 : 6),
      child: phone
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              about,
              const SizedBox(height: AppSpace.smd),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: rate),
                if (_costs) ...[
                  const SizedBox(width: AppSpace.sm),
                  Expanded(child: cost),
                ],
              ]),
              if (_costs) ...[const SizedBox(height: 10), vendor],
            ])
          : Row(children: [
              Expanded(flex: 5, child: about),
              SizedBox(width: 130, child: rate),
              if (_costs) ...[
                const SizedBox(width: 8),
                SizedBox(width: 220, child: vendor),
                const SizedBox(width: 8),
                SizedBox(width: 120, child: cost),
              ],
            ]),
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
