/// Post to agent account: the agent, the rate of every ticked row and,
/// where there is one, its vendor and cost are entered here, checked,
/// totalled, and sent in one posting. A row that is not complete is
/// named with its reason and held back; the others post.
///
/// Rates and costs are typed in the currency chosen at the top, or in
/// rupees on a row of its own; the rupees are worked out and shown under
/// them. A hotel stay is priced with its own rooms, nights and guests,
/// and its whole sum stands under it (widgets/posting_price_block.dart).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/fx_api.dart';
import '../../data/service_posting.dart';
import '../../data/visa_travel.dart' show travelDate;
import 'travel_dates_editor.dart';
import 'widgets/missing_travel_dates_alert.dart';
import 'widgets/posting_price_block.dart';
import 'widgets/search_picker.dart';
import 'widgets/service_vendors.dart';

/// What the dialog hands back to be posted.
class PostingRequest {
  const PostingRequest(this.ids, this.agentId, this.rates, this.costs,
      {this.departure = '',
      this.returnDate = '',
      this.datesOver = const [],
      this.description = '',
      this.rateFx = const {},
      this.costFx = const {},
      this.workings = const PostingWorkings()});

  /// Rows priced in another currency: what the whole row comes to in it
  /// and the ROE used.
  final Map<String, PostingFx> rateFx;
  final Map<String, PostingFx> costFx;

  /// How the price of each hotel stay was typed, and why a rate of
  /// exchange was changed.
  final PostingWorkings workings;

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

  /// The rupees of each whole row. No vendor and a cost of 0: it has none,
  /// and one that is saved with it is taken off.
  final Map<String, num> rates;
  final Map<String, ({String vendorId, num costPkr})> costs;

  /// Posts it.
  Future<PostingOutcome> postTo(ServicePostingApi api) =>
      api.postPriced(ids, workings,
          agentId: agentId,
          rates: rates,
          costs: costs,
          rateFx: rateFx,
          costFx: costFx,
          departure: departure,
          returnDate: returnDate,
          datesOver: datesOver,
          description: description);
}

/// Sends one press of Post. Throws the [PostingFailure] as the server, or
/// the line, gave it.
typedef PostingSender = Future<PostingOutcome> Function(PostingRequest ask);

/// What the Post window did, once it is closed.
class PostWindowResult {
  const PostWindowResult(
      {this.done, this.held = 0, this.gone = 0, this.tried = false});

  /// What was posted, every press of Post in this window added up. Null
  /// when nothing was answered with yes: closed without posting, refused,
  /// or no answer.
  final PostingOutcome? done;

  /// Rows the window was opened with that are still unposted.
  final int held;

  /// Rows that are no longer in the Posting Center: somebody deleted them
  /// while the window was open.
  final int gone;

  /// Something was sent, so the list behind may have changed, also when
  /// [done] is null: it is read again.
  final bool tried;
}

/// Opens the Post window over [rows] of [board]. It sends by [send] itself
/// and stays open until the answer is there, so a refusal loses nothing that
/// was typed. [refresh] reads the list again after no answer; null when it
/// could not be read.
Future<PostWindowResult> showPostWindow(
  BuildContext context, {
  required PostingBoard board,
  required List<PostingRow> rows,
  required PostingSender send,
  Future<PostingBoard?> Function()? refresh,
  List<PostingField>? line,
  Future<PostingRow?> Function(PostingRow row)? correct,
  bool showProfit = false,
}) async {
  var tried = false;
  final r = await showDialog<PostWindowResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PostToAccountDialog(
          board: board,
          rows: rows,
          send: (ask) {
            tried = true;
            return send(ask);
          },
          refresh: refresh,
          line: line,
          correct: correct,
          showProfit: showProfit));
  return r ?? PostWindowResult(held: rows.length, tried: tried);
}

class PostToAccountDialog extends ConsumerStatefulWidget {
  const PostToAccountDialog(
      {super.key,
      required this.board,
      required this.rows,
      this.send,
      this.refresh,
      this.showProfit = false,
      this.line,
      this.correct,
      this.addParty = createPostingParty});

  /// Sends the posting; the window stays open until it is answered. See
  /// [showPostWindow]. Without it the request is handed back instead.
  final PostingSender? send;

  /// Reads the list again, null when it could not be read.
  final Future<PostingBoard?> Function()? refresh;

  /// Profit under the rows: the CEO only.
  final bool showProfit;

  /// Adds a vendor or customer without leaving the posting.
  final PostingPartyCreator addParty;
  final PostingBoard board;
  final List<PostingRow> rows;

  /// What stands under the name of a row, when the server says it (hotel
  /// stays have a line of their own). Null: the next details of the list.
  final List<PostingField>? line;

  /// Opens the pencil on a row and hands it back as it is afterwards, so
  /// a missing count can be filled in without leaving the posting. Null
  /// for a login that corrects no rows.
  final Future<PostingRow?> Function(PostingRow row)? correct;

  @override
  ConsumerState<PostToAccountDialog> createState() => _State();
}

/// One ticked row while it is priced.
class _Line {
  _Line(this.row, PriceEntry rate, PriceEntry cost, {required this.stay})
      : vendorId = row.costVendorId,
        rate = RowPrice(rate,
            what: 'Rate',
            saved: SavedPrice.rateOf(row),
            stay: stay ? HotelStay.of(row.fields) : const HotelStay()),
        cost = RowPrice(cost,
            what: 'Cost',
            saved: SavedPrice.costOf(row),
            stay: stay ? HotelStay.of(row.fields) : const HotelStay());

  PostingRow row;
  RowPrice rate, cost;
  String vendorId;

  /// A hotel stay: priced with its rooms, nights and guests.
  final bool stay;
  String get id => row.id;

  /// The row as the pencil left it. A price typed here stays, unless the
  /// pencil changed the price itself.
  void corrected(PostingRow now) {
    RowPrice again(RowPrice was, SavedPrice? saved) {
      final next = RowPrice(was.top,
          what: was.what, saved: saved, stay: HotelStay.of(now.fields));
      final same = saved == null
          ? was.saved == null
          : saved.price.same(was.saved?.price) && saved.pkr == was.saved?.pkr;
      if (same && was.touched) next.state = was.state;
      return next;
    }

    final old = [rate, cost];
    if (vendorId == row.costVendorId) vendorId = now.costVendorId;
    rate = again(rate, SavedPrice.rateOf(now));
    cost = again(cost, SavedPrice.costOf(now));
    row = now;
    // Their boxes are on the screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final p in old) {
        p.dispose();
      }
    });
  }

  ({RowPriceState rate, RowPriceState cost, String vendor}) get state =>
      (rate: rate.state, cost: cost.state, vendor: vendorId);
  set state(({RowPriceState rate, RowPriceState cost, String vendor}) s) {
    rate.state = s.rate;
    cost.state = s.cost;
    vendorId = s.vendor;
  }

  void dispose() {
    rate.dispose();
    cost.dispose();
  }
}

/// What stands at the top for every row: the currency, the amount and the
/// way to charge of both sides, and the vendor.
typedef _Top = ({
  (String, num, HotelRateMode) rate,
  (String, num, HotelRateMode) cost,
  String vendor,
});

/// What Apply to all rows did, to be taken back in one step, and what stood
/// at the [top] then.
typedef _Applied = ({
  String words,
  _Top top,
  List<
      ({
        _Line line,
        ({RowPriceState rate, RowPriceState cost, String vendor}) was,
        ({RowPriceState rate, RowPriceState cost, String vendor}) now,
      })> rows,
});

class _State extends ConsumerState<PostToAccountDialog> {
  /// Priced with rooms, nights and guests.
  late final bool _stays = isStayBoard(widget.board);

  // The rate of the riyal is asked for also while everything is in
  // rupees: a 77 in a rupee box is that rate, and no price.
  late final DailyRoe _daily = DailyRoe(ref.read(fxApiProvider))..ask('SAR');

  /// The boxes at the top: the selling side and the cost side.
  late final PriceEntry _rate = _side(SavedPrice.rateOf);
  late final PriceEntry _cost = _side(SavedPrice.costOf);

  /// It opens in rupees, or in the currency the ticked rows are priced in
  /// when it is one and the same.
  PriceEntry _side(SavedPrice? Function(PostingRow) of) {
    final used = {
      for (final r in widget.rows)
        if (of(r) case final p?) p.price.currency,
    };
    return PriceEntry(_daily,
        currency: used.length == 1 ? used.first : 'PKR',
        basis: _stays ? LastHotelBasis.read() : HotelRateMode.total);
  }

  /// The cost is charged as the rate is, until somebody says otherwise or
  /// types one.
  bool _costBasisChosen = false;

  late final List<_Line> _lines = [
    for (final r in widget.rows) _Line(r, _rate, _cost, stay: _stays),
  ];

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
  late final String _sharedDescription = _shared((r) => r.description);
  late final _description = TextEditingController(text: _sharedDescription);
  String _agentId = '';
  String _allVendor = '';
  bool _tried = false;

  /// How many rows are on their way to the server, 0 while none are, and
  /// whether any ever were.
  int _sending = 0;
  bool _sent = false;

  /// Why the last press of Post was refused, or did not post every row.
  String _refused = '';

  /// What this window has posted so far, and how many of its rows somebody
  /// deleted meanwhile.
  PostingOutcome? _done;
  int _gone = 0;

  /// The server takes this many rows in one posting.
  static const _most = 200;

  /// What Apply to all rows did last, and what Undo left alone.
  _Applied? _applied;
  String _undone = '';

  /// Where there is no room for the boxes and the rows at once ([_tight]),
  /// the boxes at the top are one line once they were applied.
  bool _folded = false;
  final _page = ScrollController();

  /// Why a rate of exchange is not today's, by [PostingWorkings.key].
  final _reasons = <String, TextEditingController>{};
  final _reasonBoxes = GlobalKey();

  /// Prices equal to the rate of exchange that somebody has said yes to.
  final _meant = <(String, String, num)>{};

  bool get _costs => widget.board.canPost;

  /// B2B posts to a travel agent; B2C to a direct customer.
  bool _b2c = false;
  late final List<PostingAgent> _vendors = [...widget.board.vendors];
  late final _supply = ServiceVendors(widget.board.service);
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
      if (type == 'vendor') _supply.add(made.id);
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
    _b2c = agents.isNotEmpty && agents.every(_isCustomer);
    for (final top in [_rate, _cost]) {
      top.addListener(_redraw);
    }
    if (_costs) unawaited(_supply.read().then((_) => _redraw()));
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    for (final c in [..._reasons.values, _description]) {
      c.dispose();
    }
    _rate.dispose();
    _cost.dispose();
    _daily.dispose();
    _page.dispose();
    super.dispose();
  }

  bool _isCustomer(String id) => _customers.any((c) => c.id == id);

  /// The account [r] was allocated to: a direct customer's row is one for
  /// B2C, an agent's row is not.
  String _own(PostingRow r) => _b2c && !_isCustomer(r.agentId) ? '' : r.agentId;

  String _agentOf(PostingRow r) => _agentId.isNotEmpty ? _agentId : _own(r);

  /// The rows under the account each of them is charged to; '' for those
  /// that have none yet.
  Map<String, List<_Line>> get _accounts {
    final out = <String, List<_Line>>{};
    for (final l in _lines) {
      (out[_agentOf(l.row)] ??= []).add(l);
    }
    return out;
  }

  /// Who [id] is, as its [rows] know him when he is in no list any more.
  String _nameOf(String id, List<_Line> rows) =>
      [...widget.board.agents, ..._customers]
          .where((a) => a.id == id)
          .firstOrNull
          ?.name ??
      rows.first.row.agentName;

  // ── A changed rate of exchange ───────────────────────────────────────

  String _because(RowPrice p) =>
      _reasons[PostingWorkings.key(p.currency, p.roe ?? 0)]?.text.trim() ??
      '';

  /// The rates of exchange in this window that are not today's: each is
  /// asked about once, whichever rows and sides have it.
  List<({String key, String currency, num roe, RoeToday today, ReasonNeed need})>
      get _changedRoes {
    final out = <String,
        ({
      String key,
      String currency,
      num roe,
      RoeToday today,
      ReasonNeed need
    })>{};
    void add(ReasonNeed need, String currency, num? roe, RoeToday today) {
      if (need == ReasonNeed.no || roe == null) return;
      final key = PostingWorkings.key(currency, roe);
      out[key] =
          (key: key, currency: currency, roe: roe, today: today, need: need);
    }

    for (final top in [_rate, if (_costs) _cost]) {
      if (top.foreign) {
        add(reasonNeed(top.rate, top.today), top.currency, top.rate, top.today);
      }
    }
    for (final l in _lines) {
      for (final p in [l.rate, if (_costs) l.cost]) {
        add(p.reason, p.currency, p.roe, p.today);
      }
    }
    return out.values.toList();
  }

  // ── What holds a row back ────────────────────────────────────────────

  String get _nobody =>
      _b2c ? 'Customer not selected' : 'Agent not selected';

  /// Why this row would be held back, nothing when it can post; and which
  /// of its two prices wait for a fact of the stay.
  ({List<String> why, List<RowPrice> waiting}) _held(_Line l) {
    final r = l.row;
    final prices = [l.rate, if (_costs) l.cost];
    // The sheet says something about its rooms that is no number ("2
    // rooms"): the row waits until they are typed, whatever the price is
    // for. Pricing it as a total says nothing about them.
    final unread = [
      for (final x in r.reasons)
        if (x.endsWith(' is not a whole number')) x,
    ];
    final waiting = [
      if (!r.failed && unread.isEmpty)
        for (final p in prices)
          if (p.holds.isNotEmpty) p,
    ];
    String byPencil(String x) =>
        widget.correct == null ? x : '$x (use the pencil)';
    return (
      waiting: waiting,
      why: [
        if (r.failed) 'Validation required',
        if (_agentOf(r).isEmpty) _nobody,
        if (l.rate.figure <= 0) 'Rate required',
        if (_costs && (l.cost.figure > 0) != l.vendorId.isNotEmpty)
          l.vendorId.isEmpty ? 'Vendor missing' : 'Cost missing',
        if (!r.failed)
          ...{
            for (final x in unread) byPencil(x),
            for (final p in waiting)
              for (final x in p.holds) x == kRoomsNotStated ? byPencil(x) : x,
            for (final p in prices)
              if (p.figure > 0 && p.roe == null) 'ROE of ${p.currency} missing',
            for (final p in prices)
              if (p.reason == ReasonNeed.yes && !isReason(_because(p)))
                sayWhy(p.currency, p.roe!, p.today),
          },
      ],
    );
  }

  /// The row waits, but not as this way to charge: it is a total from now
  /// on, and the total is typed.
  void _asTotal(List<RowPrice> waiting) {
    setState(() {
      for (final p in waiting) {
        p.charge(HotelRateMode.total);
      }
    });
    waiting.first.focus.requestFocus();
  }

  /// The pencil on this row, from here.
  Future<void> _correct(_Line l) async {
    final now = await widget.correct!(l.row);
    if (now != null && mounted) setState(() => l.corrected(now));
  }

  // ── Questions ────────────────────────────────────────────────────────

  /// A question with two answers: [no] is the safe one. Null when the
  /// window was closed without an answer.
  Future<bool?> _ask(String key, String title, String text,
          {required String no, required String yes}) =>
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: ValueKey(key),
          title: Text(title),
          content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Text(text)),
          actions: [
            OutlinedButton(
                key: ValueKey('$key-yes'),
                onPressed: () => Navigator.pop(context, true),
                child: Text(yes)),
            FilledButton(
                key: ValueKey('$key-no'),
                autofocus: true,
                onPressed: () => Navigator.pop(context, false),
                child: Text(no)),
          ],
        ),
      );

  /// A rate of exchange, [roe] or today's of any currency here, typed
  /// where a price belongs.
  bool _isRoe(num figure, num? roe) =>
      figure > 0 && (figure == roe || _daily.isRate(figure));

  /// Asks whether [figure] is a price, and remembers a yes.
  Future<bool> _reallyPrice(
      String side, String currency, num figure, String where,
      {String of = 'of one row'}) async {
    final said = (side, currency, figure);
    if (_meant.contains(said)) return true;
    final what = side == 'Cost' ? 'cost' : 'price';
    final n = money(figure);
    final yes = await _ask(
        'post-ask-roe',
        'Is this a $what?',
        '$where. Is $currency $n really the $what $of?'
            .replaceAll('{n}', n)
            .replaceAll('{what}', what),
        no: 'No, go back',
        yes: 'Yes, use $n');
    if (yes != true) return false;
    _meant.add(said);
    return true;
  }

  // ── Apply to all rows ────────────────────────────────────────────────

  _Top get _top => (
        rate: (_rate.currency, _rate.figure, _rate.basis),
        cost: (_cost.currency, _cost.figure, _cost.basis),
        vendor: _allVendor,
      );

  static String _rows(int n) => '$n row${n == 1 ? '' : 's'}';

  /// "agent account", or "2 accounts" when the rows have their own. One
  /// account is what it is, whichever of the two kinds is being looked for.
  String _accountWords(Map<String, List<_Line>> accounts) {
    final ids = accounts.keys.where((id) => id.isNotEmpty);
    if (ids.length > 1) return '${ids.length} accounts';
    final customer = ids.isEmpty ? _b2c : _isCustomer(ids.first);
    return '${customer ? 'customer' : 'agent'} account';
  }

  /// "rate", "rate and cost", "rate, cost and vendor".
  static String _and(List<String> all) => all.length < 2
      ? all.join()
      : '${all.take(all.length - 1).join(', ')} and ${all.last}';

  String _vendorName(String id) =>
      _vendors.where((v) => v.id == id).map((v) => v.name).firstOrNull ?? '';

  /// What was filled in at the top for every row, was not applied since and
  /// is not on the rows: nobody can tell whether it was meant, so nothing
  /// is posted until it is applied or cleared. '' when there is none.
  String get _notApplied {
    final top = _top, then = _applied?.top;
    final rows = [
      for (final l in _lines)
        if (!l.row.failed) l,
    ];
    bool there(PriceEntry all, RowPrice Function(_Line l) of) => rows.every((l) =>
        of(l).figure == all.figure &&
        of(l).currency == all.currency &&
        (!l.stay || of(l).basis == all.basis));
    String price(PriceEntry p) => '(${p.currency} ${money(p.figure)})';
    final what = [
      if (_rate.figure > 0 &&
          then?.rate != top.rate &&
          !there(_rate, (l) => l.rate))
        'rate ${price(_rate)}',
      if (_costs &&
          _cost.figure > 0 &&
          then?.cost != top.cost &&
          !there(_cost, (l) => l.cost))
        'cost ${price(_cost)}',
      if (_costs &&
          _allVendor.isNotEmpty &&
          then?.vendor != top.vendor &&
          rows.any((l) => l.vendorId != _allVendor))
        'vendor (${_vendorName(_allVendor)})',
    ];
    if (what.isEmpty) return '';
    final one = what.length == 1;
    return 'The ${_and(what)} at the top ${one ? 'is' : 'are'} not on the '
        'rows yet. Press Apply to all rows, or clear ${one ? 'it' : 'them'}.';
  }

  Future<void> _applyAll() async {
    final rate = _rate.figure > 0, cost = _costs && _cost.figure > 0;
    final vendor = _costs && _allVendor.isNotEmpty;
    if (!rate && !cost && !vendor) {
      return setState(() {
        _applied = null;
        _undone = _costs
            ? 'Type a rate or a cost at the top, or choose a vendor, first.'
            : 'Type a rate at the top first.';
      });
    }
    for (final (top, what) in [
      if (rate) (_rate, 'Rate'),
      if (cost) (_cost, 'Cost'),
    ]) {
      if (!_isRoe(top.figure, top.foreign ? top.rate : null)) continue;
      final sure = await _reallyPrice(
          what,
          top.currency,
          top.figure,
          'You typed {n}, which is the rate of exchange, as the {what} of '
          'every row',
          of: top.basis == HotelRateMode.total
              ? 'of one row'
              : hotelBasisUnit(top.basis));
      if (!sure || !mounted) return;
    }
    // Prices that were worked out before, in the CEO's sheet or with the
    // pencil, are not replaced without a word.
    bool worked(RowPrice p) => p.saved?.worked == true && !p.touched;
    final priced = [
      for (final l in _lines)
        if ((rate && worked(l.rate)) || (cost && worked(l.cost))) l,
    ];
    var keep = false;
    if (priced.isNotEmpty) {
      final one = priced.length == 1;
      final all = await _ask(
          'post-ask-priced',
          one ? 'Replace a saved price?' : 'Replace saved prices?',
          one
              ? '${priced.single.row.text('name')} carries a price from the '
                  "CEO's sheet or the pencil. Replace it too?"
              : '${_rows(priced.length)} carry prices from the '
                  "CEO's sheet or the pencil. Replace them too?",
          no: one ? 'Keep it' : 'Keep theirs',
          yes: one ? 'Replace it' : 'Replace all');
      if (all == null || !mounted) return;
      keep = !all;
    }
    setState(() {
      var kept = 0, byHand = 0, n = 0;
      final rows = [
        for (final l in _lines)
          if (l.state case final was)
            () {
              final ownRate = keep && worked(l.rate);
              final ownCost = keep && worked(l.cost);
              final newRate = rate && !ownRate, newCost = cost && !ownCost;
              if ((rate && ownRate) || (cost && ownCost)) kept++;
              if ((newRate && l.rate.byHand) || (newCost && l.cost.byHand)) {
                byHand++;
              }
              if (newRate) l.rate.apply();
              if (newCost) l.cost.apply();
              // A cost that stays, stays with who is paid it.
              final newVendor = vendor && !ownCost;
              if (newVendor) l.vendorId = _allVendor;
              if (newRate || newCost || newVendor) n++;
              return (line: l, was: was, now: l.state);
            }(),
      ];
      final what = [
        if (rate) 'rate',
        if (cost) 'cost',
        if (vendor) 'vendor',
      ];
      _undone = '';
      _applied = (
        words: 'Replaced the ${_and(what)} in ${_rows(n)}'
            '${byHand == 0 ? '' : ' ($byHand ${byHand == 1 ? 'was' : 'were'} typed by hand)'}'
            '${kept == 0 ? '' : '; $kept saved ${kept == 1 ? 'price was' : 'prices were'} kept'}',
        top: _top,
        rows: rows,
      );
      _folded = true;
    });
    // The boxes that stood here are one line now: up to it, with what was
    // done and the first rows.
    if (_tight) _page.jumpTo(0);
  }

  /// Every row that is still as Apply left it is as it was before.
  void _undo() => setState(() {
        var left = 0;
        for (final x in _applied!.rows) {
          x.line.state == x.now ? x.line.state = x.was : left++;
        }
        _applied = null;
        _folded = false;
        _undone = left == 0
            ? ''
            : 'Taken back. ${_rows(left)} changed since then '
                '${left == 1 ? 'stays as it is' : 'stay as they are'}.';
      });

  // ── Post ─────────────────────────────────────────────────────────────

  Future<void> _submit(List<_Line> ok) async {
    if (_sending > 0) return;
    setState(() => _tried = true);
    // Said over the button.
    if (_notApplied.isNotEmpty) return;
    if (ok.isEmpty) {
      // Nothing but the reason for a changed rate is missing: to its box.
      if (_reasonBoxes.currentContext case final box?
          when _lines.any((l) => _held(l).why.length == 1)) {
        unawaited(Scrollable.ensureVisible(box,
            duration: const Duration(milliseconds: 200), alignment: 0.1));
      }
      return;
    }
    if (TravelDatesEditor.problem(_departure, _return) != null) return;
    // A price that is the rate of exchange itself and comes to next to
    // nothing stands in the wrong box more often than not.
    final odd = <(String, String, num), List<_Line>>{};
    for (final l in ok) {
      for (final p in [l.rate, if (l.vendorId.isNotEmpty) l.cost]) {
        if (p.pkr < 1000 && _isRoe(p.figure, p.foreign ? p.roe : null)) {
          (odd[(p.what, p.currency, p.figure)] ??= []).add(l);
        }
      }
    }
    for (final MapEntry(key: (side, currency, figure), value: rows)
        in odd.entries) {
      final one = rows.length == 1;
      final sure = await _reallyPrice(
          side,
          currency,
          figure,
          '{n}, which is the rate of exchange, stands as the {what} of '
          '${one ? rows.single.row.text('name') : _rows(rows.length)}',
          of: one ? 'of this row' : 'of one row');
      if (!sure || !mounted) return;
    }
    final ask = _request(ok), send = widget.send;
    if (send == null) return Navigator.pop(context, ask);
    setState(() {
      _sending = ask.ids.length;
      _sent = true;
      _refused = '';
    });
    try {
      await _answered(ask, await send(ask));
    } on PostingFailure catch (e) {
      if (e.unanswered) {
        await _unanswered(ask);
      } else {
        _refused = '${e.message} $_kept';
      }
    } catch (e, trace) {
      // Nothing the server said. The window must not stay locked.
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: trace));
      _refused = 'That did not work. $_kept Try again.';
    }
    if (mounted) setState(() => _sending = 0);
  }

  static const _kept = 'Everything typed is still here.';

  /// The server has said what it did with the rows of [ask]. All of them
  /// posted: the window has done its work. The ones it did not take stay
  /// here, with what was typed for them and why.
  Future<void> _answered(PostingRequest ask, PostingOutcome r) async {
    final refused = r.blocked.length + r.failed.length;
    final posted = r.postings.fold<int>(0, (n, p) => n + p.rows) + r.already;
    final gone = ask.ids.length - posted - refused;
    final before = _lines.length;
    _count(r);
    if (posted + gone > 0) {
      // Which ones they are the answer does not say, but the list does.
      final board = refused == 0 ? null : await widget.refresh?.call();
      if (!mounted) return;
      if (board == null) {
        _gone += gone;
        return _close(away: posted + gone);
      }
      _leaves(board);
    }
    final left = _left(ask);
    if (left == 0) return _close();
    final why = _whyNot(r).join('\n');
    _refused = _lines.length < before
        ? '${_rows(left)} not posted. $why'
        : 'Nothing was posted. $why\n$_kept';
  }

  /// How many of the rows that were sent are still here.
  int _left(PostingRequest ask) =>
      _lines.where((l) => ask.ids.contains(l.id)).length;

  /// No answer came, so nobody knows whether it was posted: the list does.
  Future<void> _unanswered(PostingRequest ask) async {
    final board = await widget.refresh?.call();
    if (!mounted) return;
    const again = 'Press Post again: nothing is charged twice.';
    if (board == null) {
      _refused = 'No answer came, and the list cannot be read either. It may '
          'have been posted all the same. $_kept $again';
      return;
    }
    final posted = _leaves(board), left = _left(ask);
    _count(PostingOutcome(postings: _postingsOf(posted), already: 0));
    if (left == 0) return _close();
    _refused = posted.isEmpty
        ? 'No answer came, and nothing is posted so far. $_kept Wait a '
            'moment and press Post again: nothing is charged twice.'
        : 'No answer came. ${_rows(left)} not posted so far. $again';
  }

  /// Adds [r] to what this window has posted.
  void _count(PostingOutcome r) => _done = PostingOutcome(
      postings: [...?_done?.postings, ...r.postings],
      already: (_done?.already ?? 0) + r.already,
      blocked: r.blocked,
      failed: r.failed);

  /// The rows that are posted on [board] now, or are no longer there, leave
  /// the window. Hands back the posted ones.
  List<PostingRow> _leaves(PostingBoard board) {
    final now = {for (final r in board.rows) r.id: r};
    final away = [
      for (final l in _lines)
        if (now[l.id]?.posted ?? true) l,
    ];
    setState(() => _lines.removeWhere(away.contains));
    if (_applied case final done?) {
      _applied = (
        words: done.words,
        top: done.top,
        rows: [
          for (final x in done.rows)
            if (!away.contains(x.line)) x,
        ],
      );
    }
    // Their boxes are on the screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final l in away) {
        l.dispose();
      }
    });
    final posted = [for (final l in away) ?now[l.id]];
    _gone += away.length - posted.length;
    return posted;
  }

  /// [rows] that turned out to be posted, as the answer would have said it.
  static List<PostingDone> _postingsOf(List<PostingRow> rows) {
    final by = <String, List<PostingRow>>{};
    for (final r in rows) {
      (by[r.invoice] ??= []).add(r);
    }
    num sum(List<PostingRow> all, num Function(PostingRow r) of) =>
        money2(all.fold<num>(0, (a, r) => a + of(r)));
    return [
      for (final e in by.entries)
        PostingDone(e.value.first.postingRef, e.key, e.value.first.agentName,
            e.value.length, sum(e.value, (r) => r.salePkr),
            costPkr: sum(e.value, (r) => r.costPkr)),
    ];
  }

  /// Each reason once, with whose it is: "Traveller One, Traveller Two:
  /// Rate required."
  static List<String> _whyNot(PostingOutcome r) {
    const most = 3;
    final by = <String, List<String>>{};
    for (final b in r.blocked) {
      (by[b.reason] ??= []).add(b.name);
    }
    for (final why in r.failed) {
      (by[why] ??= []).add('');
    }
    String who(List<String> names) {
      final said = [
        for (final n in names)
          if (n.isNotEmpty) n,
      ];
      if (said.length < names.length) return _rows(names.length);
      return '${said.take(most).join(', ')}'
          '${said.length > most ? ' and ${said.length - most} more' : ''}';
    }

    return [
      for (final e in by.entries.take(most))
        '${who(e.value)}: ${e.key}${e.key.endsWith('.') ? '' : '.'}',
      if (by.length > most)
        'And ${_rows([
              for (final e in by.entries.skip(most)) ...e.value
            ].length)} for other reasons.',
    ];
  }

  // ── Out of the window ────────────────────────────────────────────────

  /// Hands the page what was done. [away]: rows still in the list here that
  /// are not unposted any more.
  void _close({int away = 0}) => Navigator.pop(
      context,
      widget.send == null
          ? null
          : PostWindowResult(
              done: _done,
              held: _lines.length - away,
              gone: _gone,
              tried: _sent));

  /// Something was typed here that is lost with the window.
  bool get _typed =>
      _description.text.trim() != _sharedDescription ||
      _departure != _sharedDeparture ||
      _return != _sharedReturn ||
      _rate.figure > 0 ||
      _cost.figure > 0 ||
      _lines.any((l) =>
          l.rate.touched ||
          l.cost.touched ||
          l.vendorId != l.row.costVendorId);

  /// Cancel, or the back key: not while an answer is awaited, and not
  /// without a word when something was typed.
  Future<void> _leave() async {
    if (_sending > 0) return;
    if (_typed) {
      final sure = await _ask(
          'post-leave',
          'Close without posting?',
          'What you typed in this window is lost.',
          no: 'Go back',
          yes: 'Close without posting');
      if (sure != true || !mounted) return;
    }
    // A press that posted nothing has said so here already.
    if (_done case final done?
        when done.postings.isEmpty && done.already == 0) {
      _done = null;
    }
    _close();
  }

  PostingRequest _request(List<_Line> ok) {
    final costed = [
      for (final l in ok)
        if (l.vendorId.isNotEmpty) l,
    ];
    HotelPrice? sent(_Line l, RowPrice p) => !l.stay
        ? null
        : p.reason == ReasonNeed.no
            ? p.sent
            : p.sent?.because(_because(p));
    return PostingRequest(
      [for (final l in ok) l.id],
      _agentId,
      {for (final l in ok) l.id: l.rate.pkr},
      {
        for (final l in costed)
          l.id: (vendorId: l.vendorId, costPkr: l.cost.pkr),
        // No vendor yet is said of every row that has its cost boxes here,
        // whatever was saved with it: of a row that is not named the server
        // bills the cost it holds, and nobody has seen that one.
        if (_costs)
          for (final l in ok)
            if (l.vendorId.isEmpty) l.id: (vendorId: '', costPkr: 0),
      },
      departure: _departure == _sharedDeparture ? '' : _departure,
      returnDate: _return == _sharedReturn ? '' : _return,
      datesOver: [
        if (_over(_departure, _sharedDeparture)) 'departure',
        if (_over(_return, _sharedReturn)) 'return',
      ],
      description: _description.text.trim(),
      rateFx: {for (final l in ok) l.id: ?l.rate.fx},
      costFx: {for (final l in costed) l.id: ?l.cost.fx},
      workings: PostingWorkings(
        rates: {for (final l in ok) l.id: ?sent(l, l.rate)},
        costs: {for (final l in costed) l.id: ?sent(l, l.cost)},
        roeReasons: {
          for (final l in ok)
            for (final p in [l.rate, if (l.vendorId.isNotEmpty) l.cost])
              if (p.reason != ReasonNeed.no && isReason(_because(p)))
                PostingWorkings.key(p.currency, p.roe!): _because(p),
        },
      ),
    );
  }

  // ── The window ───────────────────────────────────────────────────────

  /// "1 row in PKR · 1 row at 76": the rows that are priced in another
  /// way than the top of the window says.
  String _others(List<_Line> ok) {
    final inOther = <String, int>{}, atOther = <num, int>{};
    for (final p in [for (final l in ok) l.rate]) {
      if (p.currency != _rate.currency) {
        inOther[p.currency] = (inOther[p.currency] ?? 0) + 1;
      } else if (p.foreign && p.roe != _rate.rate) {
        atOther[p.roe!] = (atOther[p.roe!] ?? 0) + 1;
      }
    }
    return [
      for (final e in inOther.entries) '${_rows(e.value)} in ${e.key}',
      for (final e in atOther.entries)
        '${_rows(e.value)} at ${fxRateText(e.key)}',
    ].join(' · ');
  }

  /// "SAR 7,520 + PKR 50,000"; '' while everything is in rupees.
  static String _inCurrencies(Iterable<RowPrice> prices) {
    final sums = <String, num>{};
    for (final p in prices) {
      final fx = p.fx;
      final (code, amount) = fx == null
          ? ('PKR', p.pkr)
          : (fx.currency, parseAmount(fx.amount) ?? 0);
      if (amount > 0) sums[code] = (sums[code] ?? 0) + amount;
    }
    final codes = sums.keys.toList()
      ..sort((a, b) => a == 'PKR' ? 1 : b == 'PKR' ? -1 : a.compareTo(b));
    return codes.every((c) => c == 'PKR')
        ? ''
        : [for (final c in codes) '$c ${money(sums[c])}'].join(' + ');
  }

  bool get _phone => MediaQuery.sizeOf(context).width < 700;

  /// A phone, or a laptop whose window is low: 1366 x 768 leaves the page
  /// 1366 x 650.
  bool get _tight => _phone || MediaQuery.sizeOf(context).height < 800;

  /// What is on its way is what stands here: while the answer is awaited
  /// no box takes a press or a key.
  Widget _locked(Widget boxes) => ExcludeFocus(
      excluding: _sending > 0,
      child: AbsorbPointer(absorbing: _sending > 0, child: boxes));

  @override
  Widget build(BuildContext context) {
    // On a phone the window is the whole screen. The boxes and the entries
    // scroll as one page over a Post button that stays, also over the
    // keyboard.
    final width = MediaQuery.sizeOf(context).width;
    final phone = _phone;
    // The smallest phones have no width to spare.
    final margin = width < 380 ? 12.0 : AppSpace.md;
    // Rate, vendor and cost beside the name need this much.
    final beside = width >= 960;
    final held = {for (final l in _lines) l.id: _held(l)};
    final accounts = _accounts;
    final ok = [
      for (final l in _lines)
        if (held[l.id]!.why.isEmpty) l,
    ];
    final total = money2(ok.fold<num>(0, (a, l) => a + l.rate.pkr));
    final cost = money2(ok.fold<num>(
        0, (a, l) => l.vendorId.isEmpty ? a : a + l.cost.pkr));
    Widget stat(String label, String value,
            {Color? color, String? k, List<String> small = const []}) =>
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
                for (final (i, s) in small.indexed)
                  if (s.isNotEmpty)
                    Text(s,
                        key: ValueKey('$k-small${i == 0 ? '' : '-$i'}'),
                        style: AppType.bodySmall(color: cc.textSecondary)
                            .copyWith(fontSize: 11.5, height: 1.35)),
              ]),
        );
    final selected = stat('Selected', '${_lines.length}');
    final ready = stat('Ready', '${ok.length}',
        color: cc.success, k: 'post-ready');
    final back = stat('Held back', '${_lines.length - ok.length}',
        color: _lines.length == ok.length ? null : cc.error, k: 'post-held');
    final inSar = _inCurrencies([for (final l in ok) l.rate]);
    final currency = stat(
        'Currency',
        !_rate.foreign
            ? 'PKR'
            : _rate.rate == null
                ? '${_rate.currency} · no ROE'
                : '${_rate.currency} · ROE ${fxRateText(_rate.rate!)}',
        k: 'post-currency',
        small: [_others(ok), if (phone) inSar]);
    final toPost = stat('Total to post', moneyPkr(total),
        k: 'post-total', small: [if (!phone) inSar]);
    final costs = [
      if (_costs) ...[
        stat('Vendor cost', moneyPkr(cost), k: 'post-vendor-cost', small: [
          _inCurrencies([
            for (final l in ok)
              if (l.vendorId.isNotEmpty) l.cost,
          ]),
        ]),
        if (widget.showProfit)
          stat('Profit', moneyPkr(money2(total - cost)),
              color: total - cost < 0 ? cc.error : cc.success),
      ],
    ];
    final cancel = TextButton(
        key: const ValueKey('post-cancel'),
        onPressed: _sending > 0 ? null : _leave,
        child: Text(_done == null ? 'Cancel' : 'Close'));
    final post = FilledButton.icon(
      key: const ValueKey('post-confirm'),
      onPressed:
          _sending > 0 || ok.length > _most ? null : () => _submit(ok),
      icon: const Icon(Icons.point_of_sale_outlined, size: 18),
      label: Text(_sending > 0
          ? 'Posting $_sending…'
          : ok.length == _lines.length
              ? 'Post ${ok.length} to ${_accountWords(accounts)}'
              : 'Post the ${ok.length} ready'),
    );
    // One long row, the whole width of the popup (owner, 21 Dec): extra
    // information about this invoice, so it is not only the names that
    // go. Optional.
    final description = _locked(SizedBox(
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
    ));
    // What keeps the button from posting, beside it: its own box may be
    // scrolled out of sight.
    final wrong = TravelDatesEditor.problem(_departure, _return);
    Widget stop(String key, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(text,
              key: ValueKey(key),
              style: AppType.bodySmall(color: cc.error)
                  .copyWith(fontWeight: FontWeight.w600)),
        );
    final tooMany = _lines.where((l) => !l.row.failed).length - _most;
    final stops = [
      // Said at the opening, before a rate is typed.
      if (tooMany > 0)
        stop(
            'post-most',
            'At most $_most rows go in one posting and ${_most + tooMany} are '
                'ticked here. Close this window and untick $tooMany, then '
                'post ${tooMany == 1 ? 'it' : 'them'} after these.'),
      if (_done?.postings case final went? when went.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
              'Posted: ${[
                for (final p in went) '${p.rows} to ${p.agent} on ${p.invoice}',
              ].join('; ')}.',
              key: const ValueKey('post-went'),
              style: AppType.bodySmall(color: cc.success)
                  .copyWith(fontWeight: FontWeight.w600)),
        ),
      if (_refused.isNotEmpty) stop('post-refused', _refused),
      if (_tried)
        if (_notApplied case final why when why.isNotEmpty)
          stop('post-not-applied', why),
      if (_tried && wrong != null) stop('post-dates-wrong', wrong),
      for (final why in {
        for (final l in _lines)
          for (final p in [l.rate, if (_costs) l.cost])
            if (!l.row.failed &&
                p.reason == ReasonNeed.yes &&
                !isReason(_because(p)))
              sayWhy(p.currency, p.roe!, p.today),
      })
        stop('post-why-rate', why),
    ];
    // One account needs no heading: the top of the window names it.
    final shown = <Object>[
      for (final e in accounts.entries) ...[
        if (accounts.length > 1) e,
        ...e.value,
      ],
    ];
    Widget heading(String id, List<_Line> rows) {
      final go = [
        for (final l in rows)
          if (held[l.id]!.why.isEmpty) l,
      ];
      return Container(
        decoration: BoxDecoration(
            color: cc.mist,
            // The first one lies in the round corners of the list.
            borderRadius: id == accounts.keys.first
                ? const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.sm))
                : null),
        padding: EdgeInsets.symmetric(
            horizontal: beside ? 12 : 10, vertical: AppSpace.sm),
        child: Text(
            [
              id.isEmpty ? _nobody : _nameOf(id, rows),
              _rows(rows.length),
              if (id.isNotEmpty) ...[
                if (go.length < rows.length) '${go.length} ready',
                moneyPkr(money2(go.fold<num>(0, (a, l) => a + l.rate.pkr))),
                'own invoice',
              ],
            ].join(' · '),
            key: ValueKey('post-account-$id'),
            style: AppType.bodySmall(
                    color: id.isEmpty ? cc.error : cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700)),
      );
    }

    final page = CustomScrollView(
      key: const ValueKey('post-page'),
      controller: _page,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.symmetric(
              horizontal: margin, vertical: AppSpace.md),
          sliver: SliverMainAxisGroup(slivers: [
            SliverToBoxAdapter(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _boxes(phone)),
            ),
            DecoratedSliver(
              decoration: BoxDecoration(
                  border: Border.all(color: cc.line),
                  borderRadius: BorderRadius.circular(AppRadius.sm)),
              sliver: SliverList.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: cc.line),
                  itemBuilder: (_, i) => switch (shown[i]) {
                        final _Line l => _entry(l, held[l.id]!,
                            phone: phone, beside: beside),
                        MapEntry<String, List<_Line>>(:final key, :final value)
                          => heading(key, value),
                        _ => const SizedBox(),
                      }),
            ),
            if (phone)
              SliverToBoxAdapter(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: AppSpace.md),
                      description,
                      const SizedBox(height: AppSpace.sm),
                      Wrap(
                          runSpacing: 8,
                          children: [selected, currency, ...costs]),
                    ]),
              ),
          ]),
        ),
      ],
    );
    final foot = Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
          horizontal: margin, vertical: phone ? AppSpace.sm : 12),
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: cc.line))),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: phone
              ? [
                  Wrap(runSpacing: 4, children: [ready, back, toPost]),
                  ...stops,
                  const SizedBox(height: AppSpace.sm),
                  Row(children: [
                    cancel,
                    const SizedBox(width: 8),
                    Expanded(child: post),
                  ]),
                ]
              : [
                  ...stops,
                  description,
                  const SizedBox(height: AppSpace.sm),
                  Row(children: [
                    Expanded(
                      child: Wrap(runSpacing: 8, children: [
                        selected, ready, back, currency, toPost, ...costs, //
                      ]),
                    ),
                    cancel,
                    const SizedBox(width: 8),
                    post,
                  ]),
                ]),
    );
    final content = Column(children: [Expanded(child: _locked(page)), foot]);
    final window = phone
        ? Dialog(
            insetPadding: EdgeInsets.zero,
            // At once over the keyboard, or the box that is typed in would
            // stay behind it.
            insetAnimationDuration: Duration.zero,
            shape: const RoundedRectangleBorder(),
            child: SafeArea(child: content),
          )
        : Dialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 880),
              child: content,
            ),
          );
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (gone, _) {
          if (!gone) unawaited(_leave());
        },
        child: window);
  }

  // ── The top of the window ────────────────────────────────────────────

  void _pickCurrency(
      PriceEntry top, RowPrice Function(_Line l) of, String to) {
    for (final l in _lines) {
      of(l).topLeaves();
    }
    top.pick(to);
    for (final l in _lines) {
      of(l).topChanged();
    }
  }

  void _chooseBasis(bool cost, HotelRateMode basis) {
    if (cost) {
      _costBasisChosen = true;
      _cost.charge(basis);
    } else {
      LastHotelBasis.keep(basis);
      _rate.charge(basis);
      // A cost that is typed already stays what it was typed for.
      if (!_costBasisChosen && _cost.amount.text.trim().isEmpty) {
        _cost.charge(basis);
      }
    }
    setState(() {
      for (final l in _lines) {
        for (final p in [l.rate, l.cost]) {
          p.topChanged(currency: false);
        }
      }
    });
  }

  /// Rows that were typed before the way to charge was changed at the top:
  /// their figures stay what they were typed for until somebody says so.
  Widget? _behind(bool phone, TextStyle style) {
    final late = [
      for (final l in _lines)
        if ([l.rate, if (_costs) l.cost].any((p) => p.behindTop)) l,
    ];
    if (late.isEmpty) return null;
    final one = late.length == 1;
    final ways = {
      for (final l in late)
        for (final p in [l.rate, l.cost])
          if (p.behindTop) p.top.basis,
    };
    final way = ways.length > 1
        ? 'as the top says'
        : ways.single == HotelRateMode.total
            ? 'as a total for the stay'
            : hotelBasisUnit(ways.single);
    final said = Text(
        '${_rows(late.length)} typed by hand ${one ? 'is' : 'are'} still '
        'charged as before${phone ? '.' : ' · '}',
        key: const ValueKey('post-behind'),
        style: style.copyWith(color: cc.warning, fontWeight: FontWeight.w600));
    final link = PriceLink(
        key: const ValueKey('post-follow'),
        text: 'Charge ${one ? 'it' : 'them'} $way too',
        phone: phone,
        onTap: () => setState(() {
              for (final l in late) {
                for (final p in [l.rate, l.cost]) {
                  if (p.behindTop) p.follow();
                }
              }
            }));
    return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center, children: [said, link]);
  }

  /// One side of the price: its currency, the amount named after how it is
  /// charged, the rate of exchange, and the rupees under them. On a phone
  /// one box to a line.
  List<Widget> _side4(PriceEntry top, {required bool cost, required bool phone}) {
    final what = cost ? 'Cost' : 'Rate', k = cost ? 'post-cost' : 'post-rate';
    final currency = PriceCurrencyBox(
        key: ValueKey('$k-currency'),
        label: '$what currency',
        value: top.currency,
        onChanged: (v) =>
            _pickCurrency(top, (l) => cost ? l.cost : l.rate, v));
    final amount = priceAmountBox(
        key: ValueKey('$k-all'),
        label: priceLabel(what, top.currency, _stays ? top.basis : null),
        controller: top.amount,
        pinned: true,
        onChanged: top.typed,
        // The key of a phone goes on to the ROE: there is more to fill in
        // before it is applied, and the boxes fold away then.
        onSubmitted: phone ? null : _applyAll);
    final roe = priceRoeBox(key: ValueKey('$k-roe'), price: top);
    final basis = PriceBasisBox(
        key: ValueKey('$k-basis'),
        label: '$what is charged',
        value: top.basis,
        onChanged: (b) => _chooseBasis(cost, b));
    final unit = top.foreign && top.figure > 0 && top.rate != null
        ? '= ${moneyPkr(money2(top.figure * top.rate!))} '
            '${priceUnit(_stays ? top.basis : null)}'
        : '';
    final (roeNote, roeWrong) = top.roeNote;
    Widget under(String key, String text, {bool wrong = false}) => Padding(
          padding: const EdgeInsets.only(top: 3, left: 4),
          child: Text(text,
              key: ValueKey(key), style: priceNoteStyle(wrong: wrong)),
        );
    if (phone) {
      return [
        currency,
        const SizedBox(height: 12),
        amount,
        if (unit.isNotEmpty) under('$k-unit', unit),
        if (top.foreign) ...[
          const SizedBox(height: 12),
          roe,
          under('$k-roe-note', roeNote, wrong: roeWrong),
        ],
        if (_stays) ...[const SizedBox(height: 12), basis],
      ];
    }
    return [
      SizedBox(
        width: 332,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 108, child: currency),
            const SizedBox(width: 10),
            Expanded(child: amount),
          ]),
          if (unit.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(left: 118),
                child: under('$k-unit', unit)),
        ]),
      ),
      if (top.foreign)
        SizedBox(
          width: 290,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 74, child: roe),
              if (_stays) ...[
                const SizedBox(width: 10),
                Expanded(child: basis),
              ],
            ]),
            under('$k-roe-note', roeNote, wrong: roeWrong),
          ]),
        )
      else if (_stays)
        SizedBox(width: 206, child: basis),
    ];
  }

  /// What Apply to all rows does, or did.
  Widget _applyWords(bool phone) {
    final style = AppType.bodySmall(color: cc.textSecondary)
        .copyWith(fontSize: 13, height: 1.4);
    // Typed at the top, not one row has it, and Post was pressed.
    final forgotten = _tried &&
        _applied == null &&
        _rate.figure > 0 &&
        _lines.every((l) => l.rate.figure <= 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!_folded || !_tight)
        Text(
            forgotten
                ? 'The rate above is in no row yet. Press Apply to all rows to '
                    'copy it into them.'
                : _rate.basis == HotelRateMode.total
                    ? 'This rate is copied into every row below. Write the '
                        'figure for one row, not the whole bill.'
                    : 'This rate is copied into every row below and worked '
                        "out with each row's rooms, nights and guests.",
            key: const ValueKey('post-apply-words'),
            style: forgotten
                ? style.copyWith(color: cc.error, fontWeight: FontWeight.w600)
                : style),
      if (_applied case final done?) ...[
        // On a phone the words take two lines, and Undo a thumb.
        Row(children: [
          Flexible(
            child: Text('${done.words}${phone ? '' : ' · '}',
                key: const ValueKey('post-applied'),
                style: style.copyWith(color: cc.textPrimary)),
          ),
          if (phone) const SizedBox(width: 12),
          PriceLink(
              key: const ValueKey('post-undo'),
              text: 'Undo',
              phone: phone,
              onTap: _undo),
        ]),
        // The rows keep how they were charged until it is applied again.
        if (done.top != _top)
          Text(
              'You changed the boxes above after that. Press Apply to all '
              'rows to use them.',
              key: const ValueKey('post-apply-again'),
              style: style.copyWith(
                  color: cc.warning, fontWeight: FontWeight.w600)),
      ] else if (_undone.isNotEmpty)
        Text(_undone,
            key: const ValueKey('post-applied'),
            style: style.copyWith(color: cc.textPrimary)),
      ?_behind(phone, style),
    ]);
  }

  /// "SAR 470 per room per night · ROE 77 · cost SAR 400": the boxes at the
  /// top where there is little room, after they were applied.
  Widget _fold() {
    String price(PriceEntry p) => '${p.currency} ${money(p.figure)}';
    final rate = _rate.figure > 0, cost = _costs && _cost.figure > 0;
    final sameWay = rate && _cost.basis == _rate.basis;
    final sameRoe = rate && (!_cost.foreign ||
        (_cost.currency == _rate.currency && _cost.rate == _rate.rate));
    String roe(PriceEntry p) =>
        p.rate == null ? '' : 'ROE ${fxRateText(p.rate!)}';
    final words = [
      if (rate) ...[
        '${price(_rate)} ${priceUnit(_stays ? _rate.basis : null)}',
        if (_rate.foreign) roe(_rate),
      ],
      if (cost) ...[
        '${rate ? 'cost' : 'Cost'} ${price(_cost)}'
            '${sameWay ? '' : ' ${priceUnit(_stays ? _cost.basis : null)}'}',
        if (!sameRoe && _cost.foreign) roe(_cost),
      ],
      if (!rate && !cost)
        'Vendor ${_vendorName(_allVendor)}',
    ].where((x) => x.isNotEmpty).join(' · ');
    return Material(
      color: cc.ink50,
      shape: RoundedRectangleBorder(
          side: BorderSide(color: cc.lineStrong),
          borderRadius: BorderRadius.circular(AppRadius.xs)),
      child: InkWell(
        key: const ValueKey('post-fold'),
        borderRadius: BorderRadius.circular(AppRadius.xs),
        onTap: () => setState(() => _folded = false),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            Expanded(
              child: Text(words,
                  style: AppType.bodySmall(color: cc.textPrimary).copyWith(
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, size: 18, color: cc.info),
            Text('Change',
                style: AppType.bodySmall(color: cc.info)
                    .copyWith(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }

  /// Everything over the entries: the account, the boxes that fill every
  /// row and the travelling dates. On a phone each box takes the width.
  List<Widget> _boxes(bool phone) {
    final folded = _tight && _folded;
    final agentMissing = _lines.any((l) => _agentOf(l.row).isEmpty);
    // Whom this charges is said by name, or by how many they are.
    final accounts = _accounts..remove('');
    final whom = accounts.length == 1
        ? _nameOf(accounts.keys.single, accounts.values.single)
        : '';
    final own = {for (final l in _lines) _own(l.row)}..remove('');
    final allocated = switch (own.length) {
      0 => null,
      1 => agentMissing ? null : '$whom, as allocated',
      final n => '$n accounts, as allocated',
    };
    final agent = SearchPickerField(
      key: ValueKey('post-agent-$_b2c'),
      label: _b2c ? 'Customer *' : 'Agent *',
      hint: allocated ?? (_b2c ? 'Choose a customer' : 'Choose an agent'),
      icon: _b2c ? Icons.person_outline : Icons.business_outlined,
      value: _agentId,
      noneLabel: own.length > 1 ? allocated : null,
      addLabel: _b2c ? 'Add new customer…' : null,
      errorText: _tried && agentMissing
          ? (_b2c ? 'Choose the customer' : 'Choose the agent')
          : null,
      options: [
        for (final a in _b2c ? _customers : widget.board.agents)
          PickOption(a.id, a.name,
              subtitle: a.code, tag: _b2c ? 'Customer' : 'Travel agent'),
      ],
      onChanged: (v) async {
        if (v == kPickerAddNew) {
          final made = await _add('customer');
          if (made != null) setState(() => _agentId = made.id);
          return;
        }
        setState(() => _agentId = v);
      },
    );
    final suppliers = _supply.offer(_vendors, _allVendor);
    final vendor = SearchPickerField(
      key: const ValueKey('post-vendor-all'),
      label: 'Vendor for all',
      hint: 'Choose a vendor',
      icon: Icons.storefront_outlined,
      value: _allVendor,
      noneLabel: 'No vendor for all',
      addLabel: 'Add new vendor…',
      options: suppliers.own,
      more: suppliers.others,
      moreLabel: kEveryVendor,
      onChanged: (v) => _pickVendor(v, (id) => _allVendor = id),
    );
    final apply = OutlinedButton.icon(
      key: const ValueKey('post-apply-all'),
      onPressed: _applyAll,
      icon: const Icon(Icons.copy_all_outlined, size: 18),
      label: const Text('Apply to all rows'),
    );
    final changed = _changedRoes;
    return [
      Text.rich(
          TextSpan(text: 'Post to ${_accountWords(accounts)}', children: [
            if (whom.isNotEmpty) ...[
              const TextSpan(text: ': '),
              TextSpan(text: whom, style: TextStyle(color: cc.gold600)),
            ],
          ]),
          style: AppType.h3().copyWith(fontSize: 20)),
      if (folded) ...[
        const SizedBox(height: AppSpace.sm),
        // Without an account nothing posts: it is asked for in sight.
        if (agentMissing) ...[
          const SizedBox(height: 6),
          phone ? agent : SizedBox(width: 300, child: agent),
          const SizedBox(height: 10),
        ],
        _fold(),
        const SizedBox(height: 6),
        _applyWords(phone),
      ] else ...[
        const SizedBox(height: 4),
        Text(
            '${agentMissing ? 'Choose ${_b2c ? 'the customer' : 'the agent'} and enter' : 'Enter'} '
            'the selling rate of each '
            '${kPostingServices[widget.board.service]?.toLowerCase() ?? ''} '
            'entry. One invoice is raised for ${switch (accounts.length) {
              0 => _b2c ? 'the customer' : 'the agent',
              1 => whom,
              final n => 'each of the $n accounts',
            }} with a line per entry, and the sale is entered in the ledger.'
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
          SizedBox(height: phone ? AppSpace.md : 12),
        ],
        if (phone) ...[
          agent,
          const SizedBox(height: 12),
          ..._side4(_rate, cost: false, phone: true),
          const SizedBox(height: 12),
          if (_costs) ...[
            vendor,
            const SizedBox(height: 12),
            ..._side4(_cost, cost: true, phone: true),
            const SizedBox(height: 12),
          ],
          apply,
        ] else ...[
          Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: 222, child: agent),
            ..._side4(_rate, cost: false, phone: false),
          ]),
          const SizedBox(height: 10),
          // The cost has a line of its own under the selling rate.
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (_costs) ...[
              SizedBox(width: 222, child: vendor),
              ..._side4(_cost, cost: true, phone: false),
            ],
            apply,
          ]),
        ],
        const SizedBox(height: 8),
        _applyWords(phone),
      ],
      Column(key: _reasonBoxes, children: [
        for (final x in changed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: WhyThisRateBox(
                key: ValueKey('post-reason-${x.key}'),
                controller: _reasons[x.key] ??=
                    TextEditingController()..addListener(_redraw),
                currency: x.currency,
                roe: x.roe,
                today: x.today,
                need: x.need),
          ),
      ]),
      if (widget.board.service == 'visa') ...[
        const SizedBox(height: AppSpace.sm),
        _dates(phone),
      ],
      SizedBox(height: phone ? AppSpace.sm : 10),
    ];
  }

  /// The travelling dates of the ticked visas: how many of them have
  /// none, and what becomes of a date picked here.
  Widget _dates(bool phone) {
    final n = _lines.length;
    final left = [
      for (final _Line(row: r) in _lines)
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
        const SizedBox(height: AppSpace.sm),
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

  // ── One entry ────────────────────────────────────────────────────────

  /// What tells this entry from the next one: under its name.
  String _details(PostingRow r) {
    final fields = widget.board.fields;
    final nameKey = fields.first.key;
    if (widget.line case final line? when line.isNotEmpty) {
      final out = StringBuffer();
      var last = '';
      for (final f in line) {
        final v = f.type == 'date' ? travelDate(r.shown(f.key)) : r.shown(f.key);
        if (f.key == nameKey || v.isEmpty) continue;
        if (last.isNotEmpty) {
          out.write(last == 'pickup' && f.key == 'dropoff' ? ' › ' : ' · ');
        }
        out.write(v);
        last = f.key;
      }
      return '$out';
    }
    final second = fields.length > 1 ? fields[1].key : nameKey;
    final third = fields
        .where((f) => f.required && f.key != nameKey && f.key != second)
        .map((f) => f.key)
        .firstOrNull;
    return [
      r.text(second),
      if (third != null) r.text(third),
    ].where((x) => x.isNotEmpty).join(' · ');
  }

  /// The stay: the hotel, its dates, and the nights, rooms and guests its
  /// price is worked out with. What nobody wrote is said, and a press on it
  /// opens the pencil.
  Widget _stay(_Line l, bool phone) {
    final r = l.row, stay = HotelStay.of(r.fields);
    final plain = AppType.bodySmall(color: cc.textSecondary);
    final hotel = r.text('hotel');
    final dates = stay.checkIn.isEmpty && stay.checkOut.isEmpty
        ? ''
        : '${stay.checkIn.isEmpty ? 'no check-in' : travelDate(stay.checkIn)}'
            ' › '
            '${stay.checkOut.isEmpty ? 'no check-out' : travelDate(stay.checkOut)}';
    final pencil = widget.correct != null;
    Widget said(String words) => Text(words, style: plain);
    Widget unsaid(String words) => Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(words,
                style: plain.copyWith(
                    color: cc.warning, fontWeight: FontWeight.w600)),
          ),
          if (pencil) ...[
            const SizedBox(width: 3),
            Icon(Icons.edit_outlined, size: 14, color: cc.warning),
          ],
        ]);
    String some(int n, String what) => '$n $what${n == 1 ? '' : 's'}';
    final parts = [
      if (!stay.dated)
        unsaid('dates missing')
      else if (stay.backwards)
        unsaid('check-out before check-in')
      else
        Text(some(stay.nights, 'night'),
            key: ValueKey('post-nights-${l.id}'),
            style: plain.copyWith(
                color: cc.textPrimary, fontWeight: FontWeight.w700)),
      stay.rooms > 0
          ? said(some(stay.rooms, 'room'))
          : unsaid('rooms not stated'),
      stay.persons > 0
          ? said(some(stay.persons, 'guest'))
          : unsaid('guests not stated'),
    ];
    final whole = !stay.dated ||
        stay.backwards ||
        stay.rooms <= 0 ||
        stay.persons <= 0;
    final lines = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (phone) ...[
        if (hotel.isNotEmpty) said(hotel),
        if (dates.isNotEmpty) said(dates),
      ] else
        Text([hotel, dates].where((x) => x.isNotEmpty).join(' · '),
            maxLines: 2, overflow: TextOverflow.ellipsis, style: plain),
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final (i, p) in parts.indexed) ...[if (i > 0) said(' · '), p],
      ]),
    ]);
    return whole && pencil
        ? Tooltip(
            message: 'Fill it in with the pencil',
            child: InkWell(
              key: ValueKey('post-correct-${l.id}'),
              borderRadius: BorderRadius.circular(4),
              onTap: () => _correct(l),
              // Room for a thumb, also when the hotel has no name.
              child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: phone ? 44 : 0),
                  child: lines),
            ),
          )
        : lines;
  }

  /// The rate or the cost of one entry: the figure in its currency, the
  /// switch to the other one, and what it is in rupees.
  Widget _price(_Line l, RowPrice p, PriceEntry top, {required bool phone}) {
    final k = p == l.rate ? 'post-rate' : 'post-cost';
    final box = priceAmountBox(
        key: ValueKey('$k-${l.id}'),
        label: '${p.what} (${p.currency})',
        controller: p.amount,
        focusNode: p.focus,
        right: true,
        errorText:
            p == l.rate && _tried && p.figure <= 0 ? 'Required' : null,
        onChanged: () => setState(p.type));
    final flip = p.other == 'PKR'
        ? null
        : CurrencySwitch(
            key: ValueKey('$k-switch-${l.id}'),
            what: '${p.what} of ${l.row.text('name')}',
            other: p.other,
            foreign: p.foreign,
            onFlip: () {
              setState(p.flip);
              if (p.figure <= 0) p.focus.requestFocus();
            });
    final small = AppType.bodySmall(color: cc.textSecondary)
        .copyWith(fontSize: 12.5, height: 1.35);
    final priced = p.foreign && p.figure > 0;
    final rupees = !priced || p.roe == null
        ? null
        : Text('= ${moneyPkr(p.unitPkr)}',
            key: ValueKey('$k-pkr-${l.id}'),
            style: small.copyWith(
                color: cc.textPrimary, fontWeight: FontWeight.w700));
    final word = priced && p.roe == null
        ? Text('no ROE',
            style:
                small.copyWith(color: cc.error, fontWeight: FontWeight.w600))
        // Emptied by Price as total: what is typed next is the whole stay.
        : l.stay && p.figure <= 0 && p.basis != top.basis
            ? Text(hotelBasisWords(p.basis),
                key: ValueKey('$k-way-${l.id}'), style: small)
            : null;
    // A rate of exchange of its own, and the way to today's.
    final own = [
      if (rupees != null &&
          (p.newerRoe != null || p.currency != top.currency)) ...[
        Text('at ${fxRateText(p.roe!)}${p.savedRoe ? ' (stored)' : ''}',
            key: ValueKey('$k-at-${l.id}'), style: small),
        if (p.newerRoe case final now?)
          PriceLink(
              key: ValueKey('$k-use-${l.id}'),
              text: 'use ${fxRateText(now)}',
              phone: phone,
              onTap: () => setState(p.useNewer)),
      ],
    ];
    if (phone) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            box,
            if (rupees != null || word != null || flip != null)
              Row(children: [
                Expanded(
                  // One line, however many rupees they are.
                  child: rupees == null
                      ? word ?? const SizedBox.shrink()
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: rupees),
                ),
                if (flip != null) ...[const SizedBox(width: 4), flip],
              ]),
            if (own.isNotEmpty)
              Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: own),
          ]);
    }
    final under = [?rupees, ?word, ...own];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: box),
        if (flip != null) ...[const SizedBox(width: 6), flip],
      ]),
      if (under.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 3, left: 4),
          child: Wrap(spacing: 4, children: under),
        ),
    ]);
  }

  /// One ticked entry with its rate, its vendor and its cost: beside each
  /// other, on a phone under the name. The sum of a hotel stay, and why an
  /// entry is held back, have the whole width under them.
  Widget _entry(_Line l, ({List<String> why, List<RowPrice> waiting}) held,
      {required bool phone, required bool beside}) {
    final r = l.row;
    final why = held.why.join(' · ');
    final about = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.text(widget.board.fields.first.key),
              overflow: TextOverflow.ellipsis,
              style: AppType.body().copyWith(fontWeight: FontWeight.w600)),
          if (l.stay)
            _stay(l, phone)
          else
            Text(_details(r),
                maxLines: widget.line == null ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.textSecondary)),
          // The last door before he is billed.
          if (r.linkCheck.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(right: beside ? AppSpace.smd : 0),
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
        ]);
    final rate = _price(l, l.rate, _rate, phone: !beside);
    final cost = _price(l, l.cost, _cost, phone: !beside);
    final suppliers = _supply.offer(_vendors, l.vendorId);
    final vendor = SearchPickerField(
      key: ValueKey('post-vendor-${r.id}'),
      label: 'Vendor',
      hint: 'Choose a vendor',
      icon: Icons.storefront_outlined,
      value: l.vendorId,
      noneLabel: 'No vendor yet',
      addLabel: 'Add new vendor…',
      options: suppliers.own,
      more: suppliers.others,
      moreLabel: kEveryVendor,
      onChanged: (v) => _pickVendor(v, (id) => l.vendorId = id),
    );
    void charge(RowPrice p, HotelRateMode to) {
      setState(() => p.charge(to));
      p.focus.requestFocus();
    }

    // The boxes stand under each other from row to row: where one row has
    // the switch, every row leaves room for it.
    final rateSwitch = _lines.any((x) => x.rate.other != 'PKR');
    final costSwitch = _lines.any((x) => x.cost.other != 'PKR');
    return Container(
      color: why.isNotEmpty && _tried
          ? cc.error.withValues(alpha: 0.06)
          : null,
      padding: beside
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
          : const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (beside)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: about),
            const SizedBox(width: 10),
            SizedBox(width: rateSwitch ? 188 : 130, child: rate),
            if (_costs) ...[
              const SizedBox(width: 10),
              SizedBox(
                  width: rateSwitch || costSwitch ? 192 : 220, child: vendor),
              const SizedBox(width: 10),
              SizedBox(width: costSwitch ? 188 : 120, child: cost),
            ],
          ])
        else ...[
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
        ],
        if (l.stay && (l.rate.sum != null || (_costs && l.cost.sum != null)))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: PriceSums(
                id: '-${l.id}',
                rate: l.rate.sum,
                cost: _costs ? l.cost.sum : null,
                stacked: !beside,
                onChargeRate: (b) => charge(l.rate, b),
                onChargeCost: (b) => charge(l.cost, b)),
          ),
        if (why.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('$why${held.waiting.isEmpty || !beside ? '' : ' · '}',
                      key: ValueKey('post-why-${r.id}'),
                      style: AppType.bodySmall(color: cc.error)
                          .copyWith(fontWeight: FontWeight.w600)),
                  if (held.waiting.isNotEmpty)
                    PriceLink(
                        key: ValueKey('post-as-total-${r.id}'),
                        text: 'Price as total',
                        phone: !beside,
                        onTap: () => _asTotal(held.waiting)),
                ]),
          ),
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
