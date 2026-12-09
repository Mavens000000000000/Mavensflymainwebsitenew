/// What a supplier's quote is worth in rupees — or why nobody knows.
///
/// ── THE BUG THIS EXISTS TO END ─────────────────────────────────────────
///
/// A Makkah hotel quotes SAR 1,500 and writes SAR in the Currency column.
/// `functions/vendor-pull.js:866` converts it correctly and stamps
/// `ratePkr` = 111,000 on the quote document. The Flutter desk never read
/// that field — `grep -rn "ratePkr" lib/` returned nothing — so it priced
/// the raw number instead:
///
///   * the customer was quoted `applyMargin(1500, 10%)` = PKR 1,650 for a
///     stay that cost PKR 111,000, on the tracker, in the quotation PDF
///     and in the emailed quote;
///   * the vendor bill posted `amountPkr: q.rate` = 1,500, so Accounts
///     Payable, the supplier's statement, payables aging and Cost of
///     Sales were each short by PKR 109,500 on that one booking.
///
/// The margins dialog told the operator "A supplier quoting in one of
/// these converts at the rate below". Nothing on the desk converted
/// anything.
///
/// ── WHY A SEALED TYPE AND NOT `int?` ──────────────────────────────────
///
/// Because `?? 0` is one character and produces exactly the outcome that
/// must never happen: a zero rendered as if it were a price. A sentinel
/// like -1 is worse — it is an `int`, so it flows into applyMargin, into
/// `_rs()` and into `amountPkr:` without anyone noticing.
///
/// A sealed type makes the compiler do the work. Every consumer must
/// handle [CostUnknown] to compile, and a case added here breaks every
/// call site at build time rather than quietly pricing something wrong.
/// "No call site can forget" is then a fact about the program rather
/// than a convention somebody has to remember.
library;

import 'hotel_procurement.dart' show VendorQuote;
import 'rate_table.dart' show RateTable;

/// PKR per one unit of a foreign currency.
///
/// Two shapes, one class:
///
///   one table    `FxRates({SAR: 74})` — `settings/currencyRates`, the
///                desk's OLD table, read the way functions/vendor-pull.js
///                read it before the first rates: one number for the
///                supplier's cost and for the price the margin is added to
///   two tables   `FxRates.split(market:, roe:)` — `settings/fxRates`
///                once the owner has saved the first rates (design 1.4):
///                costs at the market rate, prices at the agency ROE
///                (decision 7). [FxRates.fromRateTable] builds it.
///
/// ── DO NOT REUSE `currencyRatesProvider` ──────────────────────────────
///
/// `lib/core/currency/app_currency.dart` already exports a provider by
/// that name and it is the wrong table in the wrong direction:
///
///   settings/currency       lowercase keys, SAR 74.5, PKR -> foreign,
///                           the public storefront's price switcher
///   settings/currencyRates  UPPERCASE keys, SAR 74,   foreign -> PKR,
///                           procurement, kept read only since step 1
///
/// Different document, different key case, different direction, and a
/// different number for the same currency. They must not be crossed.
///
/// There are deliberately NO default rates in this class. A second
/// hardcoded table in Dart is precisely how the desk and the server come
/// to disagree about what a riyal is worth; when the table is silent the
/// answer is "unknown", which the type above can express.
class FxRates {
  const FxRates(this._pkrPerUnit) : _agencyRoe = null;

  /// Costs at [market], prices at [roe]: the rate table after the switch.
  const FxRates.split({
    required Map<String, double> market,
    required Map<String, double> roe,
  })  : _pkrPerUnit = market,
        _agencyRoe = roe;

  /// `{SAR: 74, USD: 278}` as the old Margins & currency dialog wrote it.
  /// Keys are upper-cased and non-positive rates are dropped: a rate of
  /// zero is not a conversion, it is a missing one.
  factory FxRates.fromSettings(Map<String, dynamic>? m) {
    final out = <String, double>{};
    for (final e in (m ?? const {}).entries) {
      final v = e.value;
      final n = v is num ? v.toDouble() : double.tryParse('$v');
      if (n != null && n > 0) out[e.key.trim().toUpperCase()] = n;
    }
    return FxRates(out);
  }

  /// The rates in force after the switch: each currency's market rate for
  /// costs and its agency ROE for prices. A currency the table does not
  /// hold has neither: no hidden rate.
  factory FxRates.fromRateTable(RateTable t) => FxRates.split(
        market: {for (final r in t.rows.values) r.code: r.market},
        roe: {for (final r in t.rows.values) r.code: r.agency},
      );

  static const FxRates empty = FxRates(<String, double>{});

  /// The one table, or the market rates when split.
  final Map<String, double> _pkrPerUnit;

  /// The agency ROE when split; null for one table.
  final Map<String, double>? _agencyRoe;

  bool get isEmpty => _pkrPerUnit.isEmpty;

  /// Two tables: costs at the market rate, prices at the agency ROE.
  bool get isSplit => _agencyRoe != null;

  /// PKR per unit for a COST, or null when this table cannot say.
  /// Rupees are the base, so PKR is always 1. A blank currency is not
  /// rupees (decision 8): nobody knows what it is, so there is no rate.
  double? rateFor(String currency) {
    final code = currency.trim().toUpperCase();
    if (code.isEmpty) return null;
    if (code == 'PKR') return 1;
    return _pkrPerUnit[code];
  }

  /// PKR per unit for a PRICE: the agency ROE when split, else the one
  /// table. PKR is 1; a blank currency has no rate.
  double? roeFor(String currency) {
    final code = currency.trim().toUpperCase();
    if (code.isEmpty) return null;
    if (code == 'PKR') return 1;
    return (_agencyRoe ?? _pkrPerUnit)[code];
  }

  Map<String, double> get all => Map.unmodifiable(_pkrPerUnit);
}

/// How a rupee figure came to be known, carried so the desk can show the
/// arithmetic it is trusting rather than an unexplained number.
enum FxBasis {
  /// The supplier quoted in rupees. No conversion happened.
  native,

  /// The server converted at pull time and stamped `ratePkr`.
  stamped,

  /// Converted here, from the live table.
  converted,
}

/// Why there is no rupee figure. Each maps to one thing an operator can
/// do about it; none of them maps to zero.
enum UnknownCost {
  /// The supplier has not given a number yet.
  notQuoted,

  /// They quoted in a currency the table has no rate for.
  noFxRate,

  /// The Currency cell was left empty and nothing else names the
  /// currency: not the desk, not the supplier's usual currency
  /// (decision 8). A blank is not rupees.
  noCurrency,
}

/// A quote's cost in rupees, or the reason there isn't one.
sealed class QuoteCost {
  const QuoteCost({required this.currency, required this.native});

  /// The quote's effective currency ([quoteCurrency]), upper-cased; `''`
  /// when nobody knows it.
  final String currency;

  /// Their own figure, in their own currency — kept for labelling, so
  /// the desk can say "SAR 1,500 = PKR 111,000" instead of asserting a
  /// rupee number with no provenance.
  final int native;

  bool get isKnown => this is CostInPkr;
}

class CostInPkr extends QuoteCost {
  const CostInPkr({
    required this.pkr,
    required this.basis,
    required super.currency,
    required super.native,
    this.rateUsed,
  });

  final int pkr;
  final FxBasis basis;

  /// PKR per unit at the moment this was worked out. Null for a native
  /// rupee quote, and for a server stamp that does not say which rate it
  /// was taken at (every stamp from before the switch): that rate is not
  /// ours to claim. A stamp from the new table carries its own
  /// (`fxMarket` for a cost, `fxRoe` for a price base, design 3.4).
  final double? rateUsed;

  bool get isConverted => basis != FxBasis.native;
}

class CostUnknown extends QuoteCost {
  const CostUnknown({
    required this.why,
    required super.currency,
    required super.native,
  });

  final UnknownCost why;

  /// What to tell the operator. Each sentence names the next action,
  /// because "—" in a price column starts a support conversation.
  String get message => switch (why) {
        UnknownCost.notQuoted => 'No rate given yet',
        UnknownCost.noFxRate =>
          'Quoted in ${currency.trim().toUpperCase()} and there is no '
              'rate for it in Settings › Currencies and rates — ask the '
              'owner',
        UnknownCost.noCurrency =>
          'The supplier left the currency empty. Pick it on the desk '
              'before pricing.',
      };
}

/// The quote's effective currency (decision 8), trimmed and upper-cased:
/// the sheet's Currency cell, else the desk's pick, else the currency the
/// server applied from the supplier's usual currency, else `''` —
/// nobody knows. functions/fx-rates.js `effectiveCurrency` is the same
/// rule (tool/rules/fxrates.fixtures.json pins both).
String quoteCurrency(VendorQuote q) {
  for (final c in [q.currency, q.currencyPick, q.currencyUsed]) {
    final code = c.trim().toUpperCase();
    if (code.isNotEmpty) return code;
  }
  return '';
}

/// Whether the server's stamp counts for [code]: above 0, and taken in
/// that currency — a stamp with no `currencyUsed` is from before step 1,
/// when the cell was the only currency there was. A stamp taken in
/// another currency (the server converted a blank cell with the
/// supplier's usual currency, then the desk picked another) is not this
/// quote's cost any more: kept, a PKR 1,500 stamp picked as SAR would
/// price SAR 1,500 at Rs 1,500 — the bug at the top of this file.
bool _stampCounts(VendorQuote q, String code) {
  if (q.ratePkr <= 0) return false;
  final used = q.currencyUsed.trim().toUpperCase();
  return used.isEmpty || used == code;
}

/// The market rate a stamp was taken at: a stamp from the new table
/// (`fxTable` 'fxRates') that is that rate's own product. A pair left by
/// an undo (an old-table `ratePkr` beside a step-1 `fxMarket`) is not.
double? _stampMarket(VendorQuote q) {
  final m = q.fxMarket;
  if (q.fxTable != 'fxRates' || m == null || m <= 0) return null;
  return q.ratePkr == (q.rate * m).round() ? m : null;
}

/// The ONE conversion. Everything that needs a rupee figure for a
/// supplier's quote asks here.
///
/// The order below is the design, not an implementation detail:
///
///   no number yet          -> unknown, because a blank is not a zero
///   no currency known      -> unknown, because a blank is not rupees
///   quoted in rupees       -> their own figure, untouched
///   the server stamped it  -> the server's figure WINS
///   the live table knows   -> convert here, at the market rate
///   otherwise              -> unknown, and say which currency
///
/// The server's stamp wins because it was taken at pull time, against
/// the table as it stood then, and re-deriving it later would silently
/// restate a supplier's cost every time an admin edits a rate. It counts
/// only in the currency it was taken in ([_stampCounts]).
///
/// A stamped ZERO falls through rather than winning: vendor-pull.js
/// writes `ratePkr = 0` for a currency its table has no rate for, and a
/// zero there is the server failing to convert, not a price.
QuoteCost costOf(VendorQuote q, FxRates rates) {
  final currency = quoteCurrency(q);
  final native = q.rate;
  if (native <= 0) {
    return CostUnknown(
        why: UnknownCost.notQuoted, currency: currency, native: native);
  }
  if (currency.isEmpty) {
    return CostUnknown(
        why: UnknownCost.noCurrency, currency: currency, native: native);
  }
  if (currency == 'PKR') {
    return CostInPkr(
        pkr: native, basis: FxBasis.native, currency: currency,
        native: native);
  }
  if (_stampCounts(q, currency)) {
    return CostInPkr(
        pkr: q.ratePkr, basis: FxBasis.stamped, currency: currency,
        native: native, rateUsed: _stampMarket(q));
  }
  final rate = rates.rateFor(currency);
  if (rate != null && rate > 0) {
    return CostInPkr(
        pkr: (native * rate).round(), basis: FxBasis.converted,
        currency: currency, native: native, rateUsed: rate);
  }
  return CostUnknown(
      why: UnknownCost.noFxRate, currency: currency, native: native);
}

/// The base the margin is added to (decision 7): the supplier's cost at
/// the agency ROE instead of the market rate. In this order:
///
///   1. not quoted, no currency, or rupees     -> as [costOf]
///   2. both stamps from one server pass after the switch
///      (`fxTable` 'fxRates', `priceBasePkr` and `fxMarket` above 0, and
///      `ratePkr` that market rate's own product) -> `priceBasePkr`
///   3. any other stamp that counts (taken before the switch, or the
///      pair an undo leaves)                     -> `ratePkr` itself, one
///      number for cost and price as when it was priced, so a price
///      already shown or approved does not move at the switch
///   4. no stamp, two tables (after the switch)  -> native × agency ROE,
///      else unknown
///   5. no stamp, one table (before the switch, or nothing loaded)
///                                               -> [costOf]
///
/// The stamp branches never look at [rates], so a desk whose rates are
/// still loading prices a stamped quote exactly as a loaded desk does.
QuoteCost priceBaseOf(VendorQuote q, FxRates rates) {
  final currency = quoteCurrency(q);
  final native = q.rate;
  if (native <= 0 || currency.isEmpty || currency == 'PKR') {
    return costOf(q, rates);
  }
  if (_stampCounts(q, currency)) {
    final market = _stampMarket(q);
    if (market != null && q.priceBasePkr > 0) {
      final roe = q.fxRoe;
      return CostInPkr(
          pkr: q.priceBasePkr, basis: FxBasis.stamped, currency: currency,
          native: native, rateUsed: roe != null && roe > 0 ? roe : null);
    }
    return CostInPkr(
        pkr: q.ratePkr, basis: FxBasis.stamped, currency: currency,
        native: native);
  }
  if (rates.isSplit) {
    final roe = rates.roeFor(currency);
    if (roe != null && roe > 0) {
      return CostInPkr(
          pkr: (native * roe).round(), basis: FxBasis.converted,
          currency: currency, native: native, rateUsed: roe);
    }
    return CostUnknown(
        why: UnknownCost.noFxRate, currency: currency, native: native);
  }
  return costOf(q, rates);
}
