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
