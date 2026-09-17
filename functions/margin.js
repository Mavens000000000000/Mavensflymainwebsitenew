/**
 * The selling-price rule — the Node copy of lib/data/models/margin.dart.
 *
 * Two numbers that must never be confused: COST is what the supplier
 * charges MavensFly, SELLING is what the customer is quoted. The margin
 * between them is the agency's income. The desk resolves it through
 * `settings/margins` (a deal with one supplier beats the service rate
 * card beats the house default; fixed or percent; rounded UP to a step;
 * floored at cost). The server's auto-send resolved it through
 * `settings/serviceRegistry[svc].marginPct` with a plain Math.round —
 * so the price a customer was quoted depended on which path won: a
 * request auto-sent at 3am ignored the negotiated per-vendor rule and
 * the round-to-500 setting the owner had configured, and the same
 * quote approved by hand at 9am ignored the registry percentage.
 *
 * One rule now, in both languages: the registry's Margin % is folded in
 * as the service rule wherever `settings/margins` has none, and the
 * arithmetic below is the Dart arithmetic line for line. The two are
 * pinned together by tool/rules/margin.test.mjs and test/margin_test.dart
 * stating the same cases with the same answers.
 */

/** One margin instruction, from its stored map. */
function ruleFrom(m, source = "") {
  const d = m && typeof m === "object" ? m : {};
  return {
    kind: d.kind === "fixed" ? "fixed" : "percent",
    value: Number(d.value) || 0,
    roundTo: Math.trunc(Number(d.roundTo) || 0),
    source,
  };
}

const isZero = (rule) => !rule || !(Number(rule.value) > 0);

/**
 * `settings/margins` and `settings/serviceRegistry`, folded into one
 * policy: { byVendor, byService, fallback }.
 */
function marginPolicy(settings, registry) {
  const m = settings && typeof settings === "object" ? settings : {};
  const read = (key, label) => {
    const raw = m[key];
    const out = {};
    if (!raw || typeof raw !== "object") return out;
    for (const [k, v] of Object.entries(raw)) {
      if (v && typeof v === "object") out[k] = ruleFrom(v, `${label} ${k}`);
    }
    return out;
  };
  const byService = read("byService", "service");
  for (const [k, v] of Object.entries(registry || {})) {
    if (!v || typeof v !== "object") continue;
    const pct = Number(v.marginPct) || 0;
    if (pct <= 0) continue;
    if (byService[k] && !isZero(byService[k])) continue; // explicit wins
    byService[k] = { kind: "percent", value: pct, roundTo: 0,
      source: `service registry ${k}` };
  }
  return {
    byVendor: read("byVendor", "vendor"),
    byService,
    fallback: ruleFrom(m.default, "house default"),
  };
}

/** The rule that applies to this vendor supplying this service. */
function resolveMargin(policy, { vendorId, serviceKey } = {}) {
  const p = policy || marginPolicy(null, null);
  const v = vendorId ? (p.byVendor || {})[vendorId] : null;
  if (v && !isZero(v)) return v;
  const s = serviceKey ? (p.byService || {})[serviceKey] : null;
  if (s && !isZero(s)) return s;
  return p.fallback || ruleFrom(null, "house default");
}

/**
 * A supplier's cost with the margin applied. Whole rupees; rounding
 * goes UP to the step, never to nearest; never below cost.
 */
function applyMargin(costPkr, rule) {
  const cost = Math.trunc(Number(costPkr) || 0);
  const r = rule || ruleFrom(null);
  if (cost <= 0) return { costPkr: cost, marginPkr: 0, sellingPkr: 0, rule: r };
  const raw = r.kind === "fixed" ? cost + r.value : cost * (1 + r.value / 100);
  let selling = Math.round(raw);
  if (r.roundTo > 1) {
    selling = Math.floor((selling + r.roundTo - 1) / r.roundTo) * r.roundTo;
  }
  if (selling < cost) selling = cost;
  return { costPkr: cost, marginPkr: selling - cost, sellingPkr: selling,
    rule: r };
}

module.exports = { ruleFrom, marginPolicy, resolveMargin, applyMargin };
