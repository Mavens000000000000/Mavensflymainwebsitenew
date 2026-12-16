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

import '../../core/utils/format.dart';
import 'hotel_procurement.dart' show VendorQuote;

/// PKR per one unit of a foreign currency — `settings/currencyRates`,
/// the SAME document `functions/vendor-pull.js` converts with.
///
/// ── DO NOT REUSE `currencyRatesProvider` ──────────────────────────────
///
/// `lib/core/currency/app_currency.dart` already exports a provider by
/// that name and it is the wrong table in the wrong direction:
///
///   settings/currency       lowercase keys, SAR 74.5, PKR -> foreign,
///                           the public storefront's price switcher
///   settings/currencyRates  UPPERCASE keys, SAR 74,   foreign -> PKR,
///                           procurement, written by the Margins dialog
///
/// Different document, different key case, different direction, and a
/// different number for the same currency. They must not be crossed.
///
/// There are deliberately NO default rates in this class. A second
/// hardcoded table in Dart is precisely how the desk and the server come
/// to disagree about what a riyal is worth; when the table is silent the
/// answer is "unknown", which the type above can express.
class FxRates {
  const FxRates(this._pkrPerUnit);

  /// `{SAR: 74, USD: 278}` as written by the Margins & currency dialog.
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

  static const FxRates empty = FxRates(<String, double>{});

  final Map<String, double> _pkrPerUnit;

  bool get isEmpty => _pkrPerUnit.isEmpty;

  /// PKR per unit, or null when this table cannot say. Rupees are the
  /// base, so PKR (and a blank currency, which the sheets leave empty
  /// for local suppliers) is always 1.
  double? rateFor(String currency) {
    final code = currency.trim().toUpperCase();
    if (code.isEmpty || code == 'PKR') return 1;
    return _pkrPerUnit[code];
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
}

/// A quote's cost in rupees, or the reason there isn't one.
sealed class QuoteCost {
  const QuoteCost({required this.currency, required this.native});

  /// The currency the supplier quoted in, as they wrote it.
  final String currency;

  /// Their own figure, in their own currency — kept for labelling, so
  /// the desk can say "SAR 1,500 = PKR 111,000" instead of asserting a
  /// rupee number with no provenance.
  final num native;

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

  final num pkr;
  final FxBasis basis;

  /// PKR per unit at the moment this was worked out. Null for a native
  /// rupee quote and for a server-stamped one, where the rate used is
  /// the server's and is not ours to claim.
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

  /// What to tell the operator. Both sentences name the next action,
  /// because "—" in a price column starts a support conversation.
  String get message => switch (why) {
        UnknownCost.notQuoted => 'No rate given yet',
        UnknownCost.noFxRate =>
          'Quoted in ${currency.trim().toUpperCase()} and there is no '
              'rate for it — add one under Settings › Margins & currency',
      };
}

/// The ONE conversion. Everything that needs a rupee figure for a
/// supplier's quote asks here.
///
/// The order below is the design, not an implementation detail:
///
///   no number yet          -> unknown, because a blank is not a zero
///   quoted in rupees       -> their own figure, untouched
///   the server stamped it  -> the server's figure WINS
///   the live table knows   -> convert here
///   otherwise              -> unknown, and say which currency
///
/// The server's stamp wins because it was taken at pull time, against
/// the table as it stood then, and re-deriving it later would silently
/// restate a supplier's cost every time an admin edits a rate.
///
/// A stamped ZERO falls through rather than winning: vendor-pull.js:87
/// writes `ratePkr = 0` for a currency its table has no rate for, and a
/// zero there is the server failing to convert, not a price.
QuoteCost costOf(VendorQuote q, FxRates rates) {
  final currency = q.currency;
  final native = q.rate;
  if (native <= 0) {
    return CostUnknown(
        why: UnknownCost.notQuoted, currency: currency, native: native);
  }
  final code = currency.trim().toUpperCase();
  if (code.isEmpty || code == 'PKR') {
    return CostInPkr(
        pkr: native, basis: FxBasis.native, currency: currency,
        native: native);
  }
  if (q.ratePkr > 0) {
    return CostInPkr(
        pkr: q.ratePkr, basis: FxBasis.stamped, currency: currency,
        native: native);
  }
  final rate = rates.rateFor(code);
  if (rate != null && rate > 0) {
    return CostInPkr(
        pkr: money2(native * rate), basis: FxBasis.converted,
        currency: currency, native: native, rateUsed: rate);
  }
  return CostUnknown(
      why: UnknownCost.noFxRate, currency: currency, native: native);
}
