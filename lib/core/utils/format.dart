/// How numbers are written where a person reads them.
///
/// ── WHY THIS EXISTS ────────────────────────────────────────────────────
///
/// The console printed money as a bare integer. A Selling column read
///
///     480000
///     145000
///      65000
///
/// and the desk has to count digits to tell four hundred and eighty
/// thousand from forty-eight. Every PDF in this project already knew
/// better — `NumberFormat('#,##0', 'en_PK')` appears in six of them,
/// copied out each time — so the one surface people work in all day was
/// the only one without it.
///
/// Grouped here rather than a seventh copy, and deliberately in `core`
/// so the console and the documents can share one answer to "how does
/// this company write a number".
///
/// PKR only, and no decimals: this business quotes and invoices in whole
/// rupees, and a trailing `.00` on every figure in a dense table is
/// noise that pushes the columns that matter off the edge.
library;

import 'package:intl/intl.dart';

final _grouped = NumberFormat('#,##0', 'en_PK');
final _signed = NumberFormat('+#,##0;-#,##0', 'en_PK');

/// `480000` → `480,000`. The plain grouping, for a money column that
/// already says PKR in its header.
String money(num? v) => v == null ? '—' : _grouped.format(v);

/// `480000` → `PKR 480,000`. For anywhere the unit is not already on
/// screen — a detail row, a tooltip, a quick view.
String moneyPkr(num? v) => v == null ? '—' : 'PKR ${_grouped.format(v)}';

/// `-10000` → `-10,000`, `10000` → `+10,000`.
///
/// For a figure whose SIGN is the point: an outstanding balance that has
/// gone negative is an overpayment, and a bookkeeping problem worth
/// seeing rather than a number that happens to be small.
String moneySigned(num? v) => v == null ? '—' : _signed.format(v);

/// A count, grouped once it is long enough to need it. `1200` → `1,200`.
String count(num? v) => v == null ? '—' : _grouped.format(v);

/// `0.4` → `40%`. Takes a FRACTION, not a percentage — passing 40 here
/// would render 4000%, so the name says which.
String percentOf(double fraction) =>
    '${(fraction * 100).round()}%';

/// The other direction: what a person typed, or a spreadsheet exported,
/// read back as whole rupees.
///
/// `'25,000'`, `'PKR 25,000'`, `'Rs. 25,000/-'` and `'25000.00'` are all
/// 25000. Null — and the caller says so, row by row — for anything that
/// is not a whole-rupee amount: paisa (`'12500.50'`), a negative, or no
/// digits at all.
///
/// The visa import used to strip every non-digit and parse what was
/// left, so `'25,000.00'` — the default two-decimal format of every
/// currency cell Excel or Sheets exports — posted as PKR 2,500,000
/// against the customer's receivable, a hundred times the sale, with
/// the minus on a credit note silently discarded. The journal screen
/// had the same line.
int? parsePkr(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  // Pakistani notation writes a closing "/-" after the figure. It is
  // punctuation, not a sign.
  s = s.replaceFirst(RegExp(r'/-\s*$'), '');
  final negative =
      s.startsWith('-') || (s.startsWith('(') && s.endsWith(')'));
  if (negative) return null;
  // Currency words go first, WITH the period an abbreviation carries —
  // "Rs." left a leading dot that read as a decimal point. Then every
  // other symbol; the digits, the grouping commas and the decimal
  // point stay so they can be judged.
  s = s.replaceAll(RegExp(r'[A-Za-z]+\.?'), '');
  s = s.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (!s.contains(RegExp(r'[0-9]'))) return null;
  s = s.replaceAll(',', '');
  final dot = s.indexOf('.');
  if (dot >= 0) {
    final fraction = s.substring(dot + 1);
    if (fraction.contains('.')) return null;
    // Paisa are not a thing this ledger records: a real fraction is a
    // row to reject, not a number to round.
    if (fraction.replaceAll('0', '').isNotEmpty) return null;
    s = s.substring(0, dot);
  }
  return s.isEmpty ? null : int.tryParse(s);
}
