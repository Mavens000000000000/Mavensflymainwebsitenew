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
/// better — `NumberFormat('#,##0.##', 'en_PK')` appears in six of them,
/// copied out each time — so the one surface people work in all day was
/// the only one without it.
///
/// Grouped here rather than a seventh copy, and deliberately in `core`
/// so the console and the documents can share one answer to "how does
/// this company write a number".
///
/// Amounts carry up to two decimal places (owner decision 2026-12-16).
/// A whole amount prints without `.00`, so a dense table of round
/// figures reads as it always did.
library;

import 'package:intl/intl.dart';

final _grouped = MoneyFormat();
final _signed = MoneyFormat(signed: true);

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
/// is not an amount: a negative, more than two decimal places, or no
/// digits at all. `'12500.50'` is 12500.5.
///
/// The visa import used to strip every non-digit and parse what was
/// left, so `'25,000.00'` — the default two-decimal format of every
/// currency cell Excel or Sheets exports — posted as PKR 2,500,000
/// against the customer's receivable, a hundred times the sale, with
/// the minus on a credit note silently discarded. The journal screen
/// had the same line.
num? parsePkr(String raw) {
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
    // Up to two decimal places are an amount; a third is a typo.
    if (fraction.length > 2 && fraction.substring(2).replaceAll('0', '').isNotEmpty) {
      return null;
    }
    if (fraction.replaceAll('0', '').isNotEmpty) {
      final v = double.tryParse(s);
      return v == null ? null : money2(v);
    }
    s = s.substring(0, dot);
  }
  return s.isEmpty ? null : int.tryParse(s);
}


/// An amount held to two decimal places; a whole amount stays an int,
/// so `15000` is stored and compared exactly as before.
num money2(num v) {
  final p = (v * 100).round();
  return p % 100 == 0 ? p ~/ 100 : p / 100;
}

/// What an operator typed as an amount: `15,111.20` → 15111.2, null
/// when it is not a number. At most two decimal places are kept.
num? parseAmount(String text) {
  final t = text.replaceAll(RegExp(r'[,\s]'), '').trim();
  if (t.isEmpty) return null;
  final v = double.tryParse(t);
  return v == null || !v.isFinite ? null : money2(v);
}


/// Groups an amount: `15000` → `15,000`, `15111.2` → `15,111.20`. A
/// whole amount prints without decimals; any other prints two.
class MoneyFormat {
  MoneyFormat({this.signed = false});
  final bool signed;
  static final _whole = NumberFormat('#,##0', 'en_PK');
  static final _paisa = NumberFormat('#,##0.00', 'en_PK');

  String format(num v) {
    final m = money2(v);
    final body = (m is int ? _whole : _paisa).format(m.abs());
    return m < 0 ? '-$body' : (signed ? '+$body' : body);
  }
}

final _amountWords =
    RegExp(r'(?:pkr|rs\.?|\s|,|/-)', caseSensitive: false);

/// True when [typed] is the amount [value] or a part of it, whichever way
/// it is written: 215730, 215,730, Rs. 45,250.50.
bool amountMatches(num value, String typed) {
  final t = typed.replaceAll(_amountWords, '');
  final v = double.tryParse(t);
  return v != null && ('$value'.contains(t) || v == value);
}

/// What an account's balance means, in the words beside the figure:
/// [receivable] for a customer or an agent, false for a vendor.
String partyBalanceWords(bool receivable, num balance) => balance == 0
    ? 'settled'
    : receivable
        ? (balance < 0 ? 'paid ahead' : 'owes us')
        : (balance < 0 ? 'we paid ahead' : 'we owe');
