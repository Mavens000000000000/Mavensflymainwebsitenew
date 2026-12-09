/// What MavensFly charges, as distinct from what the supplier charges.
///
/// The desk has always published the supplier's own rate straight onto
/// the customer's tracker: approving a quote wrote `tentativeRatePkr =
/// q.rate`, and that is the vendor's cost. So the customer saw the
/// wholesale price with no margin on it, before anyone had quoted them
/// anything, and any later attempt to charge more looked like a markup
/// applied after the fact.
///
/// Two numbers, and they must never be confused:
///
///   COST     what the supplier invoices MavensFly. Internal. A customer
///            must never see it, and neither must another supplier.
///   SELLING  what the customer is quoted. The only number that leaves
///            the building.
///
/// The margin between them is the agency's income and is nobody's
/// business but the agency's — §10 and §16 of the brief both say so, and
/// the type system here is what enforces it: [Quotation] has no method
/// that hands out `cost` under a customer-facing name.
library;

/// How a margin is expressed.
enum MarginKind {
  /// A flat amount in the quote's own currency.
  fixed('fixed', 'Fixed amount'),

  /// A percentage of the supplier's cost.
  percent('percent', 'Percentage');

  const MarginKind(this.id, this.label);
  final String id;
  final String label;

  static MarginKind byId(String? id) =>
      values.firstWhere((k) => k.id == id, orElse: () => MarginKind.percent);
}

/// One margin instruction.
class MarginRule {
  const MarginRule({
    this.kind = MarginKind.percent,
    this.value = 0,
    this.roundTo = 0,
    this.source = '',
  });

  final MarginKind kind;

  /// Rupees when [kind] is fixed, percentage points when it is percent.
  final double value;

  /// Round the selling price UP to a multiple of this, when non-zero.
  ///
  /// Rounding up rather than to-nearest is deliberate: rounding a
  /// selling price down takes the difference straight out of the margin,
  /// and on a PKR 500 rounding step across a few hundred bookings that
  /// is real money given away by a default nobody chose.
  final int roundTo;

  /// Where this rule came from — 'vendor', 'service: hotel', 'default'.
  /// Carried so the review screen can say WHY a margin is what it is;
  /// an operator who cannot see that will not trust the number.
  final String source;

  bool get isZero => value <= 0;

  Map<String, dynamic> toMap() => {
        'kind': kind.id,
        'value': value,
        'roundTo': roundTo,
      };

  factory MarginRule.fromMap(Map<String, dynamic>? m, {String source = ''}) {
    if (m == null) return MarginRule(source: source);
    return MarginRule(
      kind: MarginKind.byId(m['kind'] as String?),
      value: (m['value'] as num?)?.toDouble() ?? 0,
      roundTo: (m['roundTo'] as num?)?.toInt() ?? 0,
      source: source,
    );
  }
}

/// A supplier's cost with MavensFly's margin applied.
///
/// Deliberately not a record or a loose map: this is the one place in the
/// system where an internal number and a customer-facing number sit next
/// to each other, and giving them names in a type is what stops the
/// wrong one being rendered.
class Quotation {
  const Quotation({
    required this.costPkr,
    required this.marginPkr,
    required this.sellingPkr,
    required this.rule,
    this.cushionPkr = 0,
  });

  /// What the supplier charges. **Internal.**
  final int costPkr;

  /// The agency's income on this booking, the rate cushion included.
  /// **Internal.**
  final int marginPkr;

  /// What the customer is quoted. The only one that may leave.
  final int sellingPkr;

  final MarginRule rule;

  /// The part of [marginPkr] that comes from pricing at the agency ROE
  /// instead of the market rate (decision 7): the price base minus the
  /// cost. 0 for a quote with one rate for both (rupees, a stamp taken
  /// before the switch, the old desk table). **Internal.**
  final int cushionPkr;

  /// True when the margin RULE added nothing — nearly always a
  /// misconfiguration rather than a decision, so the review screen says
  /// so out loud instead of quietly quoting at cost. The rate cushion is
  /// not a margin rule: a quote whose selling price is above cost only
  /// by the cushion still says so. A quote sold at cost always does.
  bool get isAtCost => marginPkr <= 0 || marginPkr - cushionPkr <= 0;
}

/// Applies a margin rule to a supplier's cost.
///
/// Returns whole rupees. A fractional rupee on a quotation is noise, and
/// a percentage margin produces one constantly.
Quotation applyMargin(int costPkr, MarginRule rule) {
  if (costPkr <= 0) {
    // No cost means the supplier has not answered with a number. There is
    // nothing to mark up, and inventing a selling price from zero would
    // put "PKR 0" or a bare margin in front of a customer.
    return Quotation(
        costPkr: costPkr, marginPkr: 0, sellingPkr: 0, rule: rule);
  }
  final raw = switch (rule.kind) {
    MarginKind.fixed => costPkr + rule.value,
    MarginKind.percent => costPkr * (1 + rule.value / 100),
  };
  var selling = raw.round();
  if (rule.roundTo > 1) {
    selling = ((selling + rule.roundTo - 1) ~/ rule.roundTo) * rule.roundTo;
  }
  // A negative margin would mean selling below cost. That is a data-entry
  // error every time — a minus typed into a percentage field — and the
  // floor stops it reaching a customer as a real offer.
  if (selling < costPkr) selling = costPkr;
  return Quotation(
    costPkr: costPkr,
    marginPkr: selling - costPkr,
    sellingPkr: selling,
    rule: rule,
  );
}

/// Decision 7: the cost at the market rate, the price at the agency ROE.
///
/// The margin rule is applied to [priceBasePkr] — the supplier's figure
/// at the agency ROE — and the selling price is floored at [costPkr], as
/// [applyMargin] floors it. [Quotation.marginPkr] is what the agency
/// earns over the cost; [Quotation.cushionPkr] is the part of it that is
/// the rate cushion. With [priceBasePkr] equal to [costPkr] this is
/// exactly [applyMargin], field for field.
///
/// Nothing is priced while either figure is unknown (0 or below): no
/// selling price is made from half an answer.
Quotation priceWithCushion({
  required int costPkr,
  required int priceBasePkr,
  required MarginRule rule,
}) {
  if (costPkr <= 0 || priceBasePkr <= 0) {
    return Quotation(
        costPkr: costPkr, marginPkr: 0, sellingPkr: 0, rule: rule);
  }
  var selling = applyMargin(priceBasePkr, rule).sellingPkr;
  if (selling < costPkr) selling = costPkr;
  return Quotation(
    costPkr: costPkr,
    marginPkr: selling - costPkr,
    sellingPkr: selling,
    rule: rule,
    cushionPkr: priceBasePkr - costPkr,
  );
}

/// Every margin rule the agency has configured.
///
/// Resolution is most-specific-wins, and the order is the operational
/// one: a deal negotiated with one supplier beats the rate card for that
/// service, which beats the house default.
class MarginPolicy {
  const MarginPolicy({
    this.byVendor = const {},
    this.byService = const {},
    this.fallback = const MarginRule(source: 'default'),
  });

  final Map<String, MarginRule> byVendor;
  final Map<String, MarginRule> byService;
  final MarginRule fallback;

  /// The rule that applies to this vendor supplying this service.
  MarginRule resolve({String? vendorId, String? serviceKey}) {
    final v = vendorId == null ? null : byVendor[vendorId];
    if (v != null && !v.isZero) return v;
    final s = serviceKey == null ? null : byService[serviceKey];
    if (s != null && !s.isZero) return s;
    return fallback;
  }

  /// Reads `settings/margins`.
  ///
  /// Shape:
  /// ```
  /// { "default": {kind, value, roundTo},
  ///   "byService": { "hotel": {...} },
  ///   "byVendor":  { "<vendorId>": {...} } }
  /// ```
  ///
  /// [registry] is `settings/serviceRegistry`. Its per-service
  /// `marginPct` — the number the Procurement Desk's pipeline dialog
  /// calls "Margin %", and the one the server's auto-send priced from
  /// — becomes the service rule wherever this document has none. Two
  /// homes for one number is how a request auto-sent at 3am was priced
  /// from the registry percentage while the same quote approved by hand
  /// at 9am was priced from here, ignoring it. functions/margin.js
  /// folds the two identically, and tool/rules/margin.test.mjs and
  /// test/margin_test.dart state the same cases.
  factory MarginPolicy.fromSettings(Map<String, dynamic>? m,
      {Map<String, dynamic>? registry}) {
    Map<String, MarginRule> read(String key, String label) {
      final raw = m?[key];
      if (raw is! Map) return const {};
      return {
        for (final e in raw.entries)
          if (e.value is Map)
            '${e.key}': MarginRule.fromMap(
                Map<String, dynamic>.from(e.value as Map),
                source: '$label ${e.key}'),
      };
    }

    final byService = {...read('byService', 'service')};
    for (final e in (registry ?? const <String, dynamic>{}).entries) {
      if (e.value is! Map) continue;
      final pct = ((e.value as Map)['marginPct'] as num?)?.toDouble() ?? 0;
      if (pct <= 0) continue;
      final own = byService[e.key];
      if (own != null && !own.isZero) continue; // an explicit rule wins
      byService[e.key] = MarginRule(
          kind: MarginKind.percent,
          value: pct,
          source: 'service registry ${e.key}');
    }

    return MarginPolicy(
      byVendor: read('byVendor', 'vendor'),
      byService: byService,
      fallback: MarginRule.fromMap(
          m?['default'] is Map
              ? Map<String, dynamic>.from(m!['default'] as Map)
              : null,
          source: 'house default'),
    );
  }
}
