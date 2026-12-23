/// The price of an entry in the Posting Center, worked out and drawn the
/// same way in the posting window, in the pencil and in the entry's own
/// window, so that the three cannot disagree: the currency, the amount
/// named after how it is charged, the rate of exchange (ROE), the rupees
/// under it and, for a hotel stay, the whole sum.
///
/// Rupees are worked out here and never typed over a price in another
/// currency. What a price comes to is `hotelSum` (data/hotel_pricing.dart).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/storage/local_store_stub.dart'
    if (dart.library.js_interop) '../../../core/storage/local_store_web.dart';
import '../../../core/utils/format.dart';
import '../../../data/fx_api.dart';
import '../../../data/hotel_pricing.dart';
import '../../../data/service_posting.dart'
    show PostingBoard, PostingField, PostingFx, PostingRow;
import '../../../data/visa_travel.dart' show travelDate, ymdDate, ymdOf;

export '../../../data/hotel_pricing.dart';

/// Whether the rows of [board] are hotel stays: priced with their rooms,
/// their guests and the nights between two dates.
bool isStayBoard(PostingBoard board) => ['checkIn', 'checkOut']
    .every((key) => board.fields.any((f) => f.key == key));

// ── What a rate of exchange is today ───────────────────────────────────

enum RoeState {
  /// It is being asked for.
  waiting,
  known,

  /// There is none for today: the rate typed is the only one there is.
  none,

  /// The question got no answer.
  unread,
}

/// What is known of one currency's Daily ROE today.
class RoeToday {
  const RoeToday(this.state, {this.rate = 0, this.standing = false});
  final RoeState state;

  /// Rupees for one unit, while it is [RoeState.known].
  final num rate;

  /// Nobody entered a rate for today: this is the standing one.
  final bool standing;

  String get words => standing ? 'the standing rate' : "today's Daily ROE";
}

/// Today's Daily ROE of the currencies one window works in, each asked
/// for once.
class DailyRoe extends ChangeNotifier {
  DailyRoe(this._api);
  final FxApi _api;
  final _today = <String, RoeToday>{};
  bool _over = false;

  RoeToday of(String currency) =>
      _today[currency] ?? const RoeToday(RoeState.waiting);

  /// Asks for [currency], once; one that got no answer is asked again.
  void ask(String currency) {
    if (currency == 'PKR' ||
        (_today[currency]?.state ?? RoeState.unread) != RoeState.unread) {
      return;
    }
    _today[currency] = const RoeToday(RoeState.waiting);
    unawaited(_read(currency));
  }

  Future<void> _read(String currency) async {
    RoeToday now;
    try {
      final s = await _api.rate(currency);
      now = s.missing || s.value <= 0
          ? const RoeToday(RoeState.none)
          : RoeToday(RoeState.known,
              rate: s.value, standing: s.source == 'standing');
    } catch (_) {
      now = const RoeToday(RoeState.unread);
    }
    if (_over) return;
    _today[currency] = now;
    notifyListeners();
  }

  /// Whether [figure] is the rate of exchange of a currency today: then
  /// somebody may have typed it as a price.
  bool isRate(num figure) => _today.values
      .any((t) => t.state == RoeState.known && t.rate == figure);

  @override
  void dispose() {
    _over = true;
    super.dispose();
  }
}

/// Whether a price typed now at a rate of exchange has to say why it is
/// not today's: [maybe] when today's could not be read, and the server
/// has the last word.
enum ReasonNeed { no, maybe, yes }

ReasonNeed reasonNeed(num? roe, RoeToday today) =>
    roe == null || roe <= 0
        ? ReasonNeed.no
        : switch (today.state) {
            RoeState.known =>
              roe == today.rate ? ReasonNeed.no : ReasonNeed.yes,
            RoeState.unread => ReasonNeed.maybe,
            RoeState.none || RoeState.waiting => ReasonNeed.no,
          };

/// The fewest letters that are a reason, as the server counts them.
const kReasonLetters = 3;
bool isReason(String text) => text.trim().length >= kReasonLetters;

/// How every refusal of a rate of exchange without its reason begins, the
/// server's too.
const kSayWhy = 'Say why the rate was changed';

/// "Say why the rate was changed: SAR 78, today's Daily ROE is 77."
String sayWhy(String currency, num roe, RoeToday today) =>
    '$kSayWhy: $currency ${fxRateText(roe)}'
    '${today.state == RoeState.known ? ', ${today.words} is ${fxRateText(today.rate)}' : ''}.';

// ── The figures ────────────────────────────────────────────────────────

/// Two decimals at most, as every amount is kept: 470, 470.5.
String _plain(num v) => '${money2(v)}';

/// As a box shows it: 36,190.
String _grouped(num v) => v <= 0 ? '' : MoneyFormat().format(v);

num _figure(String text) => parseAmount(text) ?? 0;

/// What [figure], at [from] rupees for one, is in a currency of [to]
/// rupees for one: the figure for a box, or '' when no figure comes to
/// the same rupees to the paisa. Then the price is typed anew: one that
/// nobody ever named is not put in its place.
String sameMoney(num figure, {required num? from, required num? to}) {
  if (figure <= 0 || from == null || to == null || from <= 0 || to <= 0) {
    return '';
  }
  final pkr = money2(figure * from), there = money2(pkr / to);
  return money2(there * to) == pkr ? _grouped(there) : '';
}

/// A price while it is typed: its currency, the amount, the rate of
/// exchange and, for a hotel stay, how it is charged. The boxes at the
/// top of the posting window, and those of the pencil.
class PriceEntry extends ChangeNotifier {
  PriceEntry(this.daily,
      {this._currency = 'PKR', this._basis = HotelRateMode.total}) {
    daily.addListener(_fill);
    daily.ask(_currency);
    _fill();
  }

  final DailyRoe daily;
  final amount = TextEditingController();
  final roe = TextEditingController();
  String _currency;
  HotelRateMode _basis;

  /// Somebody typed in the box since the window opened.
  bool byHand = false;
  bool _roeByHand = false;

  /// What stood here before the currency was changed, and the amount it
  /// became: back on it, the same price is there again.
  ({String currency, String amount, String roe, bool hand, String became})?
      _left;

  String get currency => _currency;
  bool get foreign => _currency != 'PKR';
  HotelRateMode get basis => _basis;
  num get figure => _figure(amount.text);
  RoeToday get today => daily.of(_currency);

  /// Rupees for one unit; null while nobody knows.
  num? get rate => foreign ? parseRateInput(roe.text).value : 1;

  /// Today's rate, in a box nobody has typed in.
  void _fill() {
    if (foreign &&
        !_roeByHand &&
        roe.text.isEmpty &&
        today.state == RoeState.known) {
      roe.text = fxRateText(today.rate);
    }
    notifyListeners();
  }

  void typed() {
    byHand = true;
    notifyListeners();
  }

  void typedRoe() {
    _roeByHand = true;
    notifyListeners();
  }

  void charge(HotelRateMode basis) {
    _basis = basis;
    notifyListeners();
  }

  /// [price] in the boxes, as if nobody had typed in them; null empties
  /// them.
  void show(HotelPrice? price) {
    _currency = price?.currency ?? 'PKR';
    _basis = price?.basis ?? HotelRateMode.total;
    amount.text = _grouped(_figure(price?.rate ?? ''));
    roe.text = price?.roe ?? '';
    _roeByHand = roe.text.isNotEmpty;
    byHand = false;
    _left = null;
    daily.ask(_currency);
    _fill();
  }

  /// Another currency. The amount goes along only while it is the same
  /// money.
  void pick(String to) {
    if (to == _currency) return;
    final was = (
      currency: _currency,
      amount: amount.text,
      roe: roe.text,
      hand: _roeByHand,
    );
    final wasRate = rate, back = _left;
    daily.ask(to);
    _currency = to;
    if (back != null && back.currency == to && back.became == amount.text) {
      amount.text = back.amount;
      roe.text = back.roe;
      _roeByHand = back.hand;
    } else {
      _roeByHand = false;
      roe.text = '';
      _fill();
      amount.text = sameMoney(_figure(was.amount), from: wasRate, to: rate);
    }
    _left = (
      currency: was.currency,
      amount: was.amount,
      roe: was.roe,
      hand: was.hand,
      became: amount.text,
    );
    notifyListeners();
  }

  /// The line under the ROE: what it is, and where it comes from; the
  /// second says that something is wrong.
  (String, bool) get roeNote {
    if (!foreign) return ('', false);
    final read = parseRateInput(roe.text);
    if (read.error case final why?) return (why, true);
    final typed = read.value;
    if (typed == null) {
      return switch (today.state) {
        RoeState.waiting => ("Getting today's rate…", false),
        RoeState.none => (
            'There is no $_currency rate for today in Daily ROE. Type the '
                'ROE.',
            true
          ),
        RoeState.unread => (
            "Today's Daily ROE could not be read. Type the ROE.",
            true
          ),
        RoeState.known => ('Type the ROE.', true),
      };
    }
    final one = '1 $_currency = PKR ${fxRateText(typed)}';
    return (
      today.state != RoeState.known
          ? '$one, typed here.'
          : typed == today.rate
              ? '$one (${today.words}).'
              : '$one (${today.words} is ${fxRateText(today.rate)}).',
      false
    );
  }

  @override
  void dispose() {
    daily.removeListener(_fill);
    amount.dispose();
    roe.dispose();
    super.dispose();
  }
}

// ── A price that belongs to a row ──────────────────────────────────────

/// The selling rate or the vendor cost a row has already.
class SavedPrice {
  const SavedPrice._(this.price, this.pkr, this.fx, {required this.worked});

  static SavedPrice? rateOf(PostingRow r) =>
      _of(r.pricing, r.pricedAt, r.salePkr);
  static SavedPrice? costOf(PostingRow r) =>
      _of(r.costPricing, r.costFx, r.costPkr);

  /// With its sum it is the price that was typed. Without one it is what
  /// the whole row costs, in the currency it was priced in.
  static SavedPrice? _of(HotelPricing? pricing, PostingFx? fx, num pkr) =>
      pricing != null
          ? SavedPrice._(pricing.typed, pkr, fx, worked: true)
          : pkr <= 0
              ? null
              : SavedPrice._(
                  fx == null
                      ? HotelPrice(
                          basis: HotelRateMode.total, rate: _plain(pkr))
                      : HotelPrice(
                          basis: HotelRateMode.total,
                          rate: fx.amount,
                          currency: fx.currency,
                          roe: fx.rate),
                  pkr,
                  fx,
                  worked: false);

  final HotelPrice price;

  /// The rupees of the whole row.
  final num pkr;
  final PostingFx? fx;

  /// It was saved with its sum: by the pencil, or from the CEO's sheet.
  final bool worked;
}

/// One price of one row: as the row has it, as it stands in the boxes
/// now, and what that comes to.
///
/// A price nobody touches keeps its rupees to the paisa, its rate of
/// exchange and its reason: nothing is asked about it again.
mixin RowMoney {
  /// "Rate" or "Cost".
  String get what;
  SavedPrice? get saved;

  /// The stay as it was saved, and as it stands now. One without dates or
  /// counts for a service that has none.
  HotelStay get savedStay;
  HotelStay get stay;

  String get currency;
  HotelRateMode get basis;
  num get figure;

  /// Rupees for one unit of [currency]; null while nobody knows.
  num? get roe;
  RoeToday get today;

  /// The rupees of the row stay although the stay was changed.
  bool get kept => false;

  bool get foreign => currency != 'PKR';

  /// As it is sent; null for an empty box.
  HotelPrice? get typed => figure <= 0
      ? null
      : HotelPrice(
          basis: basis,
          rate: _plain(figure),
          currency: currency,
          roe: foreign && roe != null ? fxRateText(roe!) : '');

  /// Somebody changed the price here.
  bool get touched => switch (typed) {
        final now? => !now.same(saved?.price),
        null => saved != null,
      };

  /// Nobody changed the price, but the stay is another size: the same
  /// price comes to another amount.
  bool get moved => !kept && _resized;
  bool get _resized =>
      !touched &&
      saved != null &&
      hotelUnits(basis, savedStay) != hotelUnits(basis, stay);

  bool get _asSaved => saved != null && !touched && !moved;

  HotelSum? get _worked =>
      hotelSum(basis, figure, currency: currency, roe: roe, stay: stay);

  /// What it comes to; null while something is missing. The rupees in it
  /// are the ones that are saved and posted.
  HotelSum? get sum {
    final now = _worked;
    // An amount that was kept for another size of the stay has no sum.
    if (now == null || kept && _resized) return null;
    return _asSaved ? now.at(saved!.pkr) : now;
  }

  /// The rupees of the whole row; 0 while they cannot be worked out.
  num get pkr => _asSaved
      ? saved!.pkr
      : typed == null
          ? 0
          : _worked?.amountPkr ?? 0;

  /// The whole row in the other currency, as it is kept beside the
  /// rupees; null for a price in rupees.
  PostingFx? get fx {
    if (!foreign || pkr <= 0) return null;
    if (_asSaved && saved!.fx != null) return saved!.fx;
    final now = _worked;
    return now == null
        ? null
        : (
            currency: currency,
            amount: fxAmountText(now.amountFx),
            rate: fxRateText(now.roe),
          );
  }

  /// The price to send beside the rupees. None for one from before its
  /// sum was kept that is some paisa beside its rupees: the rupees saved
  /// are the ones that are posted.
  HotelPrice? get sent {
    final now = _worked;
    return now == null || (now.amountPkr - pkr).abs() >= 0.005 ? null : typed;
  }

  /// What is missing to work it out.
  List<String> get holds =>
      figure <= 0 ? const [] : hotelPriceHolds(basis, stay);

  /// The rate of exchange its saved price has: it was asked about when
  /// that was saved.
  bool get savedRoe =>
      saved?.price.currency == currency &&
      roe != null &&
      num.tryParse(saved!.price.roe) == roe;

  /// Whether it has to say why its rate of exchange is not today's.
  ReasonNeed get reason => foreign && figure > 0 && !savedRoe
      ? reasonNeed(roe, today)
      : ReasonNeed.no;

  /// The figure as it stands, one unit of it, in rupees; 0 while its rate
  /// of exchange is not known.
  num get unitPkr => basis == HotelRateMode.total && pkr > 0
      ? pkr
      : roe == null
          ? 0
          : money2(figure * roe!);
}

/// The rate or the cost of one row in the posting window. While its box
/// is empty it goes by the top of the window: the currency, the way to
/// charge, the ROE. With a figure in it, only the ROE at the top still
/// moves it, and not the ROE a saved price came with.
class RowPrice with RowMoney {
  RowPrice(this.top,
      {required this.what,
      this.saved,
      this.stay = const HotelStay()}) {
    if (saved?.price case final price?) {
      amount.text = _grouped(_figure(price.rate));
      _currency = price.currency;
      _basis = price.basis;
      _roe = num.tryParse(price.roe);
      top.daily.ask(price.currency);
    }
  }

  @override
  final String what;

  /// The boxes of its side at the top of the window.
  final PriceEntry top;
  @override
  final SavedPrice? saved;
  @override
  final HotelStay stay;
  @override
  HotelStay get savedStay => stay;

  final amount = TextEditingController();
  final focus = FocusNode();
  String? _currency;
  HotelRateMode? _basis;
  num? _roe;

  /// Typed or switched on the row itself since the window opened or since
  /// Apply to all rows.
  bool byHand = false;

  /// How it is charged was chosen for this row alone.
  bool _ownWay = false;

  /// Before the last switch to rupees: back on it, the same price is
  /// there again.
  ({RowPriceState was, String became})? _left;

  @override
  String get currency => _currency ?? top.currency;
  @override
  HotelRateMode get basis => _basis ?? top.basis;
  @override
  num get figure => _figure(amount.text);
  @override
  num? get roe => !foreign
      ? 1
      : _roe ?? (currency == top.currency ? top.rate : null);
  @override
  RoeToday get today => top.daily.of(currency);

  /// The currency beside rupees this row can be typed in; 'PKR' when it
  /// has no other, and then there is nothing to switch.
  String get other => foreign
      ? currency
      : _left?.was.currency ??
          (top.foreign ? top.currency : saved?.price.currency ?? 'PKR');

  /// The rate of exchange this row can go over to when it has one of its
  /// own: the one at the top, or today's when the top is in another
  /// currency. Null when there is none, or it is the same.
  num? get newerRoe {
    final now = _roe == null || !foreign ? null : _rateNow(currency);
    return now == _roe ? null : now;
  }

  num? _rateNow(String code) => code == top.currency
      ? top.rate
      : switch (top.daily.of(code)) {
          RoeToday(state: RoeState.known, :final rate) => rate,
          _ => null,
        };

  void type() {
    byHand = true;
    _currency ??= top.currency;
    _basis ??= top.basis;
  }

  /// It was typed before another way to charge was chosen at the top. No
  /// figure is multiplied by itself: somebody has to say [follow].
  bool get behindTop =>
      byHand &&
      figure > 0 &&
      !_ownWay &&
      basis != top.basis &&
      basis != saved?.price.basis;
  void follow() => _basis = top.basis;

  /// SAR to PKR or back. The price goes along while it is the same money.
  void flip() {
    final now = state, to = foreign ? 'PKR' : other;
    final back = _left;
    if (!foreign && back != null && back.became == amount.text) {
      state = back.was;
      _left = null;
    } else {
      final byTop = to == 'PKR' || to == top.currency;
      final toRoe = to == 'PKR'
          ? 1
          : byTop || saved?.price.currency != to
              ? _rateNow(to)
              : num.tryParse(saved!.price.roe);
      final text = sameMoney(figure, from: roe, to: toRoe);
      _left = foreign ? (was: now, became: text) : null;
      if (figure > 0) _basis = basis;
      _currency = to;
      _roe = byTop ? null : toRoe;
      amount.text = text;
    }
    byHand = true;
  }

  /// The [newerRoe] from now on.
  void useNewer() {
    _roe = currency == top.currency ? null : newerRoe;
    byHand = true;
  }

  /// Charged another way on this row alone. A figure belongs to the way
  /// it was typed for: a nightly rate is never taken as the price of the
  /// stay, nor the other way round, so the box is emptied.
  void charge(HotelRateMode to) {
    _currency = currency;
    _basis = to;
    _ownWay = true;
    _left = null;
    amount.clear();
    byHand = true;
  }

  /// What stands at the top, on this row.
  void apply() {
    amount.text = top.amount.text;
    _currency = top.currency;
    _basis = top.basis;
    _ownWay = false;
    _roe = null;
    _left = null;
    byHand = false;
  }

  /// The top is about to change its currency: a price that went by its
  /// ROE keeps the one it had.
  void topLeaves() {
    if (figure > 0 && foreign && currency == top.currency) {
      _roe ??= top.rate;
    }
  }

  /// The top has changed, its currency too: an empty box goes by it again,
  /// but for a way to charge that was chosen for this row.
  void topChanged({bool currency = true}) {
    if (amount.text.trim().isNotEmpty) return;
    if (currency) _currency = _roe = null;
    if (!_ownWay) _basis = null;
  }

  RowPriceState get state => RowPriceState._(
      amount.text, _currency, _basis, _ownWay, _roe, byHand);
  set state(RowPriceState s) {
    amount.text = s.amount;
    _currency = s.currency;
    _basis = s.basis;
    _ownWay = s.ownWay;
    _roe = s.roe;
    byHand = s.byHand;
  }

  void dispose() {
    amount.dispose();
    focus.dispose();
  }
}

/// How one price of a row stands, to be put back by Undo.
@immutable
class RowPriceState {
  const RowPriceState._(this.amount, this.currency, this.basis, this.ownWay,
      this.roe, this.byHand);
  final String amount;
  final String? currency;
  final HotelRateMode? basis;
  final num? roe;
  final bool ownWay, byHand;

  @override
  bool operator ==(Object other) =>
      other is RowPriceState &&
      other.amount == amount &&
      other.currency == currency &&
      other.basis == basis &&
      other.ownWay == ownWay &&
      other.roe == roe &&
      other.byHand == byHand;
  @override
  int get hashCode =>
      Object.hash(amount, currency, basis, ownWay, roe, byHand);
}

/// The rate or the cost of one hotel stay in the pencil and in the
/// entry's window: its boxes, and what of it has to be saved. The rooms,
/// the guests and the nights come from the boxes beside it ([stay]).
class StayPrice extends ChangeNotifier with RowMoney {
  StayPrice(this.daily, {required this.what, required this._saved, required HotelStay stay})
      : _savedStay = stay,
        _stay = stay {
    boxes = PriceEntry(daily)
      ..show(saved?.price)
      ..addListener(notifyListeners);
    why = TextEditingController(text: saved?.price.roeReason ?? '')
      ..addListener(notifyListeners);
  }

  final DailyRoe daily;
  @override
  final String what;
  SavedPrice? _saved;
  @override
  SavedPrice? get saved => _saved;
  HotelStay _savedStay;
  @override
  HotelStay get savedStay => _savedStay;
  late final PriceEntry boxes;

  /// What stands here has been saved.
  void nowSaved(SavedPrice? saved, HotelStay stay) {
    _saved = saved;
    _savedStay = _stay = stay;
    _kept = _asked = false;
    notifyListeners();
  }

  /// As it was saved again.
  void reset() {
    boxes.show(saved?.price);
    why.text = saved?.price.roeReason ?? '';
    _kept = _asked = false;
    notifyListeners();
  }

  /// Why the rate of exchange is not today's.
  late final TextEditingController why;

  HotelStay _stay;
  @override
  HotelStay get stay => _stay;
  set stay(HotelStay now) {
    _stay = now;
    notifyListeners();
  }

  bool _kept = false;
  @override
  bool get kept => _kept;

  /// The rooms or the dates were corrected, and the amount stays as it
  /// was saved (false: it is worked out again).
  set kept(bool now) {
    _kept = now;
    notifyListeners();
  }

  @override
  String get currency => boxes.currency;
  @override
  HotelRateMode get basis => boxes.basis;
  @override
  num get figure => boxes.figure;
  @override
  num? get roe => boxes.rate;
  @override
  RoeToday get today => boxes.today;

  /// The server asked why, although nothing here said it would.
  bool _asked = false;
  void askWhy() {
    _asked = true;
    notifyListeners();
  }

  @override
  ReasonNeed get reason =>
      _asked && foreign ? ReasonNeed.yes : super.reason;

  /// Charged another way. What was typed just now stays; a saved figure
  /// belongs to the way it was saved for.
  void charge(HotelRateMode to) {
    if (!boxes.byHand && saved != null) boxes.amount.clear();
    boxes.charge(to);
    _asItWas();
  }

  /// Another currency, in the boxes of [PriceEntry.pick].
  void pick(String to) {
    boxes.pick(to);
    _asItWas();
  }

  /// Back on the currency and the way to charge it was saved with, and no
  /// figure came along: the saved price is there again. An empty box would
  /// take it off.
  void _asItWas() {
    final was = saved?.price;
    if (figure <= 0 && was?.currency == currency && was?.basis == basis) {
      boxes.show(was);
    }
  }

  /// There is something to save.
  bool get changed => touched || moved;

  /// As it is saved, with the reason where one is needed.
  HotelPrice? get toSave => switch (typed) {
        final p? => HotelPrice(
            basis: p.basis,
            rate: p.rate,
            currency: p.currency,
            roe: p.roe,
            roeReason: reasonText),
        null => null,
      };
  String get reasonText => reason == ReasonNeed.no
      ? (touched ? '' : saved?.price.roeReason ?? '')
      : why.text.trim();

  /// Why it cannot be saved as it stands; '' when it can. A price nobody
  /// changed is never asked about.
  String get problem {
    if (!changed) return '';
    if (typed == null) {
      // An emptied box takes the price off. One that is empty because the
      // currency or the way to charge was changed is not finished yet.
      final was = saved!.price;
      return was.currency == currency && was.basis == basis
          ? ''
          : '$what is empty. Type it in $currency, or go back to '
              '${was.currency}, ${hotelBasisWords(was.basis)}.';
    }
    if (foreign && roe == null) {
      final (note, wrong) = boxes.roeNote;
      return '$what is typed in $currency but has no ROE. '
          '${wrong ? note : 'Type the ROE beside it, or change its '
              'currency to PKR.'}';
    }
    if (holds.isNotEmpty) {
      return '${holds.join('. ')}. Fill it in, or choose Total for the stay.';
    }
    return reason == ReasonNeed.yes && !isReason(why.text)
        ? sayWhy(currency, roe!, today)
        : '';
  }

  /// The price with its sum as the server will send it back, to show
  /// until the list is read again. [was] is what the row had.
  HotelPricing? after(HotelPricing? was) {
    if (!changed) return kept ? null : was;
    final now = sum;
    return now == null
        ? null
        : HotelPricing(
            basis: basis,
            rate: money2(figure),
            currency: currency,
            roe: now.roe,
            roeReason: reasonText,
            words: now.words);
  }

  @override
  void dispose() {
    boxes.dispose();
    why.dispose();
    super.dispose();
  }
}

/// How hotel prices were charged the last time in the posting window of
/// this computer. A total until somebody chooses: nothing is multiplied
/// by itself.
abstract final class LastHotelBasis {
  static const _key = 'mf.posting.hotelBasis';

  /// Also where the browser keeps nothing: for as long as the console is
  /// open.
  static HotelRateMode? _now;

  static HotelRateMode read() {
    String? kept;
    try {
      kept = readLocal(_key);
    } catch (_) {
      // A private window, or a browser that blocks site data.
    }
    return [
          for (final m in HotelRateMode.values)
            if (m.name == kept) m,
        ].firstOrNull ??
        _now ??
        HotelRateMode.total;
  }

  static void keep(HotelRateMode basis) {
    _now = basis;
    try {
      writeLocal(_key, basis.name);
    } catch (_) {}
  }

  @visibleForTesting
  static void forget() => _now = null;
}

// ── The boxes ──────────────────────────────────────────────────────────

/// "Rate per room per night (SAR)", "Cost per row (PKR)": the amount is
/// named after what it is the price of.
String priceLabel(String what, String currency, [HotelRateMode? basis]) =>
    '$what ${priceUnit(basis)} ($currency)';

/// "per room per night"; "per row" for a total and for the services that
/// are priced by the row.
String priceUnit([HotelRateMode? basis]) =>
    basis == null || basis == HotelRateMode.total
        ? 'per row'
        : hotelBasisUnit(basis);

/// An amount as it is typed, or pasted from a message: "Rs. 45,000", "PKR
/// 45,000/-". A word goes with the full stop behind it, which would be the
/// decimal point otherwise: Rs 0.45.
final _digits = [
  FilteringTextInputFormatter.deny(RegExp(r'[^0-9,.\s]+[,.\s]*')),
  FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
];

/// The small grey line under a box.
TextStyle priceNoteStyle({bool wrong = false}) =>
    AppType.bodySmall(color: wrong ? cc.error : cc.textTertiary)
        .copyWith(fontSize: 13, height: 1.4);

class PriceCurrencyBox extends ConsumerWidget {
  const PriceCurrencyBox(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged});
  final String label, value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final codes = {
      'PKR', 'SAR', 'USD', 'AED', //
      for (final c
          in ref.watch(fxCurrenciesProvider).value ?? const <FxCurrency>[])
        if (c.active) c.code,
      value,
    };
    return DropdownButtonFormField<String>(
      // Drawn anew when the currency is changed by something else.
      key: ValueKey('$label $value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final c in codes) DropdownMenuItem(value: c, child: Text(c)),
      ],
      onChanged: (v) => onChanged(v ?? 'PKR'),
    );
  }
}

class PriceBasisBox extends StatelessWidget {
  const PriceBasisBox(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged});
  final String label;
  final HotelRateMode value;
  final ValueChanged<HotelRateMode> onChanged;

  @override
  Widget build(BuildContext context) =>
      DropdownButtonFormField<HotelRateMode>(
        key: ValueKey('$label ${value.name}'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: [
          for (final b in kHotelBases)
            DropdownMenuItem(
                value: b,
                child: Text(hotelBasisWords(b),
                    overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => onChanged(v ?? value),
      );
}

/// A box for an amount. With [pinned] its name stands on its edge also
/// while it is empty: a long one has no room inside. In the rows the
/// figures stand under each other, on the [right]. Enter goes to the next
/// box, or does [onSubmitted].
TextField priceAmountBox(
        {required Key key,
        required String label,
        required TextEditingController controller,
        required VoidCallback onChanged,
        VoidCallback? onSubmitted,
        FocusNode? focusNode,
        String? errorText,
        bool pinned = false,
        bool right = false}) =>
    TextField(
      key: key,
      controller: controller,
      focusNode: focusNode,
      inputFormatters: _digits,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textAlign: right ? TextAlign.right : TextAlign.start,
      textInputAction:
          onSubmitted == null ? TextInputAction.next : TextInputAction.done,
      decoration: InputDecoration(
          isDense: true,
          labelText: label,
          errorText: errorText,
          floatingLabelBehavior: pinned ? FloatingLabelBehavior.always : null),
      onChanged: (_) => onChanged(),
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
    );

/// The rate of exchange of [price]; the line under it says what is wrong
/// with it ([PriceEntry.roeNote]).
TextField priceRoeBox({required Key key, required PriceEntry price}) =>
    TextField(
      key: key,
      controller: price.roe,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
          isDense: true,
          labelText: 'ROE',
          floatingLabelBehavior: FloatingLabelBehavior.always,
          error: price.roeNote.$2 ? const SizedBox.shrink() : null),
      onChanged: (_) => price.typedRoe(),
    );

/// "Why this rate?": asked once for a currency and a rate that is not
/// today's, and kept on record with the entry.
class WhyThisRateBox extends StatelessWidget {
  const WhyThisRateBox(
      {super.key,
      required this.controller,
      required this.currency,
      required this.roe,
      required this.today,
      required this.need,
      this.onChanged});
  final TextEditingController controller;
  final VoidCallback? onChanged;
  final String currency;
  final num roe;
  final RoeToday today;
  final ReasonNeed need;

  @override
  Widget build(BuildContext context) {
    final rate = '$currency ${fxRateText(roe)}';
    final missing = need == ReasonNeed.yes && !isReason(controller.text);
    return TextField(
      controller: controller,
      onChanged: onChanged == null ? null : (_) => onChanged!(),
      maxLength: 300,
      decoration: InputDecoration(
        isDense: true,
        labelText: 'Why this rate? ($rate)',
        hintText: 'For example: agreed with the agent',
        counterText: '',
        errorText: missing
            ? '$rate is not ${today.words} (${fxRateText(today.rate)}). '
                'Say why; it is kept on record.'
            : null,
        helperText: missing
            ? null
            : need == ReasonNeed.maybe
                ? "Today's Daily ROE could not be read. Say why if $rate "
                    'is another rate.'
                : 'Kept on record with the entry.',
      ),
    );
  }
}

// ── The rows of the posting window ─────────────────────────────────────

/// SAR | PKR: the currency one price of one row is typed in. A tap changes
/// to the other one.
class CurrencySwitch extends StatelessWidget {
  const CurrencySwitch(
      {super.key,
      required this.what,
      required this.other,
      required this.foreign,
      required this.onFlip});

  /// Whose price it is, for a screen reader.
  final String what;

  /// The currency beside rupees, and whether it is the one in use.
  final String other;
  final bool foreign;
  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context) {
    Widget half(String code, bool on) => Container(
          alignment: Alignment.center,
          width: 33,
          color: on ? cc.textPrimary : null,
          child: Text(code,
              style: AppType.bodySmall(
                      color: on ? cc.surface : cc.textTertiary)
                  .copyWith(
                      fontSize: 11.5,
                      height: 1.2,
                      letterSpacing: 0.2,
                      fontWeight: FontWeight.w700)),
        );
    final look = Container(
      height: 26,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          color: cc.surface,
          border: Border.all(color: cc.lineStrong)),
      child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [half(other, foreign), half('PKR', !foreign)]),
    );
    return Semantics(
      button: true,
      label: '$what in ${foreign ? other : 'PKR'}. '
          'Change to ${foreign ? 'PKR' : other}',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Type it in ${foreign ? 'PKR' : other}',
        child: InkWell(
          onTap: onFlip,
          borderRadius: BorderRadius.circular(7),
          // As high as the box beside it, and room for a thumb.
          child: SizedBox(
              height: 44, child: Center(widthFactor: 1, child: look)),
        ),
      ),
    );
  }
}

/// A word that is pressed inside a line of text.
class PriceLink extends StatelessWidget {
  const PriceLink(
      {super.key, required this.text, required this.onTap, this.phone = false});
  final String text;
  final VoidCallback onTap;
  final bool phone;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: phone ? 44 : 0, minWidth: phone ? 44 : 0),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: Text(text,
                style: AppType.bodySmall(color: cc.info).copyWith(
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: cc.info)),
          ),
        ),
      );
}

/// The sums of a hotel row, for the sale and for the cost, in the words
/// that go on the invoice line and on the vendor bill.
class PriceSums extends StatelessWidget {
  const PriceSums(
      {super.key,
      this.id = '',
      this.rate,
      this.cost,
      this.stacked = false,
      this.onChargeRate,
      this.onChargeCost});
  final String id;
  final HotelSum? rate, cost;

  /// Under each other, where there is no room beside each other.
  final bool stacked;

  /// Charges this row another way; without it the sum is read only.
  final ValueChanged<HotelRateMode>? onChargeRate, onChargeCost;

  @override
  Widget build(BuildContext context) {
    final style = AppType.bodySmall(color: cc.textPrimary).copyWith(
        fontSize: 13.5,
        height: 1.4,
        letterSpacing: -0.15,
        fontWeight: FontWeight.w700);
    Widget line(String key, String words, HotelSum sum, String what,
        ValueChanged<HotelRateMode>? onCharge) {
      final text = Text(words, key: ValueKey('$key$id'), style: style);
      if (onCharge == null) return text;
      return PopupMenuButton<HotelRateMode>(
        key: ValueKey('$key-basis$id'),
        tooltip: '$what is charged ${hotelBasisWords(sum.basis).toLowerCase()}. '
            'Press to change it on this row',
        initialValue: sum.basis,
        onSelected: (b) => b == sum.basis ? null : onCharge(b),
        itemBuilder: (_) => [
          PopupMenuItem(
              enabled: false,
              height: 36,
              child: Text('$what of this row is charged',
                  style: AppType.bodySmall(color: cc.textSecondary))),
          for (final b in kHotelBases)
            PopupMenuItem(value: b, child: Text(hotelBasisWords(b))),
        ],
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: stacked ? 44 : 0),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: text),
            Icon(Icons.arrow_drop_down, size: 18, color: cc.textSecondary),
          ]),
        ),
      );
    }

    final lines = [
      if (rate case final sum?)
        line('post-sum', sum.words, sum, 'Rate', onChargeRate),
      if (cost case final sum?)
        line('post-cost-sum', 'Cost: ${sum.words}', sum, 'Cost', onChargeCost),
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: cc.ink50, borderRadius: BorderRadius.circular(AppRadius.xs)),
      child: stacked
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, l) in lines.indexed) ...[
                if (i > 0) Divider(height: 1, color: cc.line),
                Align(alignment: Alignment.centerLeft, child: l),
              ],
            ])
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpace.lg,
              runSpacing: 2,
              children: lines),
    );
  }
}

// ── The pencil and the entry's window ──────────────────────────────────

/// The sum behind [pkr], the rupees of [row], in the currency it was priced
/// in: "SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77". '' for a plain
/// amount, and for a sum that is not its own any more. It stands behind
/// those rupees, so one in rupees does not end in them again.
String savedSumWords(PostingRow row, HotelPricing? pricing, num pkr) {
  if (pricing == null) return '';
  final sum = hotelSum(pricing.basis, pricing.rate,
      currency: pricing.currency,
      roe: pricing.roe,
      stay: HotelStay.of(row.fields));
  if (sum == null || (sum.amountPkr - pkr).abs() >= 0.005) return '';
  return !sum.foreign && sum.basis == HotelRateMode.total
      ? 'total for the stay'
      : sum.wordsInCurrency.replaceFirst(
          RegExp('${RegExp.escape(' = ${moneyPkr(pkr)}')}(?= |\$)'), '');
}

/// What the price of a stay is worked out with: its dates, picked, with the
/// nights they come to, and the rooms and guests.
class StayFactsBoxes extends StatelessWidget {
  const StayFactsBoxes(
      {super.key,
      required this.id,
      required this.fields,
      required this.boxes,
      required this.onChanged,
      this.unread = const {}});

  /// What the sheet says where a count belongs ([PostingRow.unread]).
  final Map<String, String> unread;

  /// What the keys of its boxes begin with.
  final String id;
  final List<PostingField> fields;

  /// The text of every detail, by its key: `checkIn`, `rooms`…
  final Map<String, TextEditingController> boxes;
  final ValueChanged<HotelStay> onChanged;

  static const keys = ['checkIn', 'checkOut', 'rooms', 'guests'];

  void _tell() => onChanged(HotelStay.of(
      {for (final k in keys) k: boxes[k]?.text.trim() ?? ''}));

  /// "City *", "Check-in (fill in later)".
  static String labelOf(PostingField f) => '${f.label}'
      '${f.required ? ' *' : f.need ? ' (fill in later)' : ''}';

  /// Under the empty box of a count the sheet has only words for, while
  /// nothing is [typed] in it; null when there is nothing to say.
  static String? unreadWords(String? said, String typed) =>
      said == null || typed.trim().isNotEmpty
          ? null
          : 'The sheet says "$said". Type a whole number.';

  @override
  Widget build(BuildContext context) {
    PostingField? field(String key) =>
        fields.where((f) => f.key == key).firstOrNull;
    final dates = field('checkIn');
    final counts = [
      for (final k in ['rooms', 'guests'])
        if (boxes[k] case final box?)
          Expanded(
            child: TextField(
              key: ValueKey('$id-$k'),
              controller: box,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                  isDense: true,
                  errorText: unreadWords(unread[k], box.text),
                  errorMaxLines: 4,
                  labelText: field(k) == null ? k : labelOf(field(k)!)),
              onChanged: (_) => _tell(),
            ),
          ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      StayDatesBoxes(
          id: id,
          checkIn: boxes['checkIn']!.text.trim(),
          checkOut: boxes['checkOut']!.text.trim(),
          note: dates == null
              ? ''
              : labelOf(dates).substring(dates.label.length),
          onChanged: (from, to) {
            boxes['checkIn']!.text = from;
            boxes['checkOut']!.text = to;
            _tell();
          }),
      if (counts.isNotEmpty) ...[
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, box) in counts.indexed) ...[
            if (i > 0) const SizedBox(width: AppSpace.sm),
            box,
          ],
        ]),
      ],
    ]);
  }
}

/// Check-in and check-out, picked and never typed, with the nights they
/// come to. A check-out cannot stand before its check-in.
class StayDatesBoxes extends StatelessWidget {
  const StayDatesBoxes(
      {super.key,
      required this.id,
      required this.checkIn,
      required this.checkOut,
      required this.onChanged,
      this.note = ''});

  /// What the keys of the two boxes begin with.
  final String id;

  /// `YYYY-MM-DD` or ''. A text from a sheet that is no date is shown as
  /// it stands, to be replaced or cleared.
  final String checkIn, checkOut;
  final void Function(String checkIn, String checkOut) onChanged;

  /// Behind the name of a date that is not there: " (fill in later)".
  final String note;

  Future<void> _pick(BuildContext context, bool arriving) async {
    final from = ymdDate(checkIn), to = ymdDate(checkOut);
    final first = arriving || from == null ? DateTime(2020) : from;
    final last = DateTime(2100);
    var start = (arriving ? from ?? to : to ?? from) ?? DateTime.now();
    if (start.isBefore(first)) start = first;
    if (start.isAfter(last)) start = last;
    final picked = await showDatePicker(
        context: context,
        initialDate: start,
        firstDate: first,
        lastDate: last,
        helpText: arriving ? 'Check-in' : 'Check-out');
    if (picked == null) return;
    if (!arriving) return onChanged(checkIn, ymdOf(picked));
    // A check-out that is now before the check-in is asked for again: it
    // is not moved to a day nobody picked.
    onChanged(ymdOf(picked),
        to != null && to.isBefore(picked) ? '' : checkOut);
  }

  @override
  Widget build(BuildContext context) {
    final stay = HotelStay(checkIn: checkIn, checkOut: checkOut);
    Widget box(String key, String label, String value, bool arriving) =>
        InkWell(
          key: ValueKey('$id-$key'),
          onTap: () => _pick(context, arriving),
          borderRadius: BorderRadius.circular(AppRadius.xs),
          child: InputDecorator(
            decoration: InputDecoration(
              isDense: true,
              labelText: '$label${value.isEmpty ? note : ''}',
              floatingLabelBehavior: FloatingLabelBehavior.always,
              suffixIconConstraints:
                  const BoxConstraints(minWidth: 40, minHeight: 40),
              suffixIcon: value.isEmpty
                  ? const Icon(Icons.calendar_today_outlined, size: 16)
                  : IconButton(
                      tooltip: 'Clear',
                      constraints:
                          const BoxConstraints(minWidth: 40, minHeight: 40),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => arriving
                          ? onChanged('', checkOut)
                          : onChanged(checkIn, ''),
                    ),
            ),
            // Whole, also in half the width of a phone.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value.isEmpty ? 'Not set' : travelDate(value),
                  style: AppType.body(
                      color: value.isEmpty
                          ? cc.textTertiary
                          : ymdDate(value) == null
                              ? cc.error
                              : cc.textPrimary)),
            ),
          ),
        );
    final (words, wrong) = switch (stay) {
      _ when stay.backwards => ('Check-out is before check-in.', true),
      _ when stay.sameDay => ('Nights: 0 (same-day stay)', false),
      _ when stay.dated => ('Nights: ${stay.nights}', false),
      _ => ('Nights: counted once both dates are in', false),
    };
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Expanded(child: box('checkIn', 'Check-in', checkIn, true)),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: box('checkOut', 'Check-out', checkOut, false)),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(words,
                key: ValueKey('$id-nights'),
                style: AppType.bodySmall(
                        color: wrong
                            ? cc.error
                            : stay.dated
                                ? cc.textPrimary
                                : cc.textTertiary)
                    .copyWith(
                        fontWeight: stay.dated ? FontWeight.w700 : null)),
          ),
        ]);
  }
}

/// The price block of one hotel stay in the pencil and in the entry's
/// window: how it is charged, currency, amount, ROE, the rupees and the
/// sum in bold. It follows the rooms, guests and dates beside it.
class HotelPriceBlock extends StatelessWidget {
  const HotelPriceBlock(
      {super.key,
      required this.id,
      required this.amountKey,
      required this.price,
      required this.wholeLabel});

  /// What the keys of its boxes begin with, and the key of the amount.
  final String id, amountKey;
  final StayPrice price;

  /// The name of the box when the price is for the whole stay: "Sale
  /// amount for the whole stay".
  final String wholeLabel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([price, price.daily]),
      builder: (context, _) => LayoutBuilder(builder: (context, room) {
            final p = price, boxes = p.boxes;
            final wide = room.maxWidth >= 400;
            final total = p.basis == HotelRateMode.total;
            final basis = PriceBasisBox(
                key: ValueKey('$id-basis'),
                label: '${p.what} is charged',
                value: p.basis,
                onChanged: p.charge);
            final currency = PriceCurrencyBox(
                key: ValueKey('$id-currency'),
                label: '${p.what} currency',
                value: p.currency,
                onChanged: p.pick);
            final amount = priceAmountBox(
                key: ValueKey(amountKey),
                label: total
                    ? '$wholeLabel (${p.currency})'
                    : priceLabel(p.what, p.currency, p.basis),
                controller: boxes.amount,
                pinned: true,
                onChanged: boxes.typed);
            final roe = priceRoeBox(key: ValueKey('$id-roe'), price: boxes);
            final sum = p.sum;
            final (roeNote, roeWrong) = boxes.roeNote;
            final unit = p.figure > 0 && p.foreign && p.roe != null
                ? '= ${moneyPkr(money2(p.figure * p.roe!))}'
                    '${total ? '' : ' ${hotelBasisUnit(p.basis)}'}'
                : '';
            const gap = SizedBox(width: AppSpace.sm, height: AppSpace.sm);
            Widget pair(Widget a, Widget b) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: a),
                  gap,
                  Expanded(flex: 2, child: b),
                ]);
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (wide) ...[
                    pair(basis, currency),
                    gap,
                    p.foreign ? pair(amount, roe) : amount,
                  ] else ...[
                    basis,
                    gap,
                    p.foreign ? pair(currency, roe) : currency,
                    gap,
                    amount,
                  ],
                  if (unit.isNotEmpty || roeNote.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, left: 4),
                      child: Wrap(spacing: 12, children: [
                        if (unit.isNotEmpty)
                          Text(unit,
                              key: ValueKey('$id-unit'),
                              style: priceNoteStyle()),
                        if (roeNote.isNotEmpty)
                          Text(roeNote,
                              key: ValueKey('$id-roe-note'),
                              style: priceNoteStyle(wrong: roeWrong)),
                      ]),
                    ),
                  if (sum != null && p.typed != null) ...[
                    const SizedBox(height: 6),
                    PriceSums(rate: sum, stacked: !wide, id: '-$id'),
                  ],
                  if (p.holds.isNotEmpty && (p.changed || sum == null))
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 4),
                      child: Text(p.holds.join(' · '),
                          key: ValueKey('$id-holds'),
                          style: AppType.bodySmall(color: cc.error)
                              .copyWith(fontWeight: FontWeight.w600)),
                    ),
                  // The rooms or the dates were corrected: the price
                  // follows them, or stays as it was agreed. One that waited
                  // for them had no amount to stay at.
                  if ((p.moved || p.kept) && p.saved!.pkr > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, left: 4),
                      child: Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                                p.kept
                                    ? 'Stays ${moneyPkr(p.saved!.pkr)}, as '
                                        'it was saved.'
                                    : 'Worked out for the changed stay. It '
                                        'was ${moneyPkr(p.saved!.pkr)}.',
                                style: priceNoteStyle()),
                            PriceLink(
                                key: ValueKey('$id-keep'),
                                text: p.kept
                                    ? 'Work it out again'
                                    : 'Keep ${moneyPkr(p.saved!.pkr)}',
                                phone: !wide,
                                onTap: () => p.kept = !p.kept),
                          ]),
                    ),
                  if (p.reason != ReasonNeed.no && p.roe != null) ...[
                    const SizedBox(height: AppSpace.smd),
                    WhyThisRateBox(
                        key: ValueKey('$id-why'),
                        controller: p.why,
                        currency: p.currency,
                        roe: p.roe!,
                        today: p.today,
                        need: p.reason),
                  ],
                ]);
          }));
}
