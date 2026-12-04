/// The console's number box in INTERIM mode (D2 §3.6, batch S2; reused
/// by S3 and S4).
///
/// ── WHAT IT DOES, AND WHAT IT DOES NOT ─────────────────────────────────
///
/// Every money, percentage and count box in the console parses what was
/// typed in its own way, and several of those ways store a number other
/// than the one typed: `int.tryParse` reads "85,000" as nothing, and the
/// screen's `?? 0` then stores Rs 0. Which formats a box should ACCEPT
/// is the owner's open question BF-18. Until it is answered, this box
/// only refuses to let a misread through (D3-Q6, answered yes):
///
///   * it is handed the screen's OWN parse (the expression the save code
///     already uses) and compares its result with a strict reading of
///     the text;
///   * when they agree, the line under the box says what will be saved
///     ("Will be saved as Rs 85,000") and Save goes ahead exactly as
///     today: the save code runs its own unchanged expression on the
///     same text, so it receives the same type and the same value;
///   * when they disagree, the line says so in the approved sentence
///     ("This box would save Rs 0 for "85,000". Type it as 85000.") and
///     the screen refuses to save.
///
/// Nothing is reformatted while typing, so each screen's parse still sees
/// exactly what it expects. A number that saves correctly today never
/// stops.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import 'admin_ui.dart' show rs;

/// What a box holds. S3 adds `percent`, S4 adds `rate`.
enum NumberKind { money, count }

/// The dialog-level line shown when Save is pressed while a box stops:
/// the reason itself is under the box, once (critique 8).
const kNumberStopProblem = 'Not saved: check the numbers marked above.';

/// The most significant digits a reading WITH A FRACTION may have and
/// still be compared exactly as a double; a longer one stops. A whole
/// number is compared digit for digit at any length (B-S2-1): what the
/// screen's parse gave is written out in full and must match the typed
/// digits, so a number the browser cannot hold exactly (above 2^53)
/// stops, and one it can hold saves as today.
const kNumberMaxDigits = 15;

/// What a box would save, compared with what was typed.
class NumberReading {
  const NumberReading({
    required this.typed,
    required this.saved,
    required this.agrees,
    required this.line,
  });

  /// The text as typed, trimmed.
  final String typed;

  /// The SCREEN'S OWN parse of the text: what the save code stores.
  final num? saved;

  /// True: Save goes ahead exactly as today.
  final bool agrees;

  /// "Will be saved as Rs 85,000", or the stop sentence.
  final String line;
}

/// Reads [text] the strict way and compares it with [screenParse].
///
/// [zeroNote] follows a value of 0 ("Will be saved as Rs 0: no refund
/// owed"). [blankLine] is what blank means when the screen's parse of a
/// blank box gives no value (S4: "blank removes the rate"). [format]
/// replaces the kind's own way of writing a value.
NumberReading readTypedNumber(
  String text, {
  required num? Function(String text) screenParse,
  NumberKind kind = NumberKind.money,
  String zeroNote = '',
  String blankLine = 'Will be saved blank',
  String Function(num v)? format,
}) {
  final typed = text.trim();
  final saved = screenParse(text);
  String show(num v) => format != null
      ? format(v)
      : kind == NumberKind.money
          ? (v is int ? rs(v) : 'Rs $v')
          : '$v';
  String agreeLine() => saved == null
      ? blankLine
      : 'Will be saved as ${show(saved)}${saved == 0 ? zeroNote : ''}';

  // Blank agrees: the screen decides what blank means, and the line says it.
  if (typed.isEmpty) {
    return NumberReading(
        typed: typed, saved: saved, agrees: true, line: agreeLine());
  }

  final r = _StrictReading.of(typed, kind);
  if (r.saves(saved)) {
    return NumberReading(
        typed: typed, saved: saved, agrees: true, line: agreeLine());
  }

  final String ending;
  if (r.tooLong) {
    ending = 'Type at most $kNumberMaxDigits digits.';
  } else if (!r.readable) {
    ending = kind == NumberKind.money
        ? 'Type the amount in figures only, for example 85000.'
        : 'Type figures only, for example 2.';
  } else if (r.hasFraction) {
    ending = kind == NumberKind.money
        ? 'Type whole rupees only, without paisa, for example '
            '${r.sign}${r.digits}.'
        : 'Type a whole number.';
  } else {
    // Offered only when typing it that way would really save it.
    final plain = '${r.sign}${r.digits}';
    ending = r.saves(screenParse(plain))
        ? 'Type it as $plain.'
        : 'This box cannot store it as typed.';
  }
  return NumberReading(
    typed: typed,
    saved: saved,
    agrees: false,
    line: r.tooLong
        // A fraction with more than 15 significant digits cannot be
        // compared exactly, so the box cannot say what would be saved.
        ? 'This box cannot check a number as long as "$typed". $ending'
        : 'This box would save ${saved == null ? 'nothing' : show(saved)} '
            'for "$typed". $ending',
  );
}

/// [v] written out in full when it is a whole number ("-16",
/// "1234567890123456"), else null. Exact on every platform without
/// BigInt (which would add kilobytes to the bundle): a native `int` as it
/// is held; in the browser, where every number is a double, the digits
/// JavaScript prints for it (exact for a whole number below 10^21, which
/// prints with no exponent); a whole double elsewhere through `toInt`.
String? _wholeDigits(num v) {
  if (v == 0) return '0';
  if (v is int && !kIsWeb) return '$v';
  if (!v.isFinite || v != v.truncateToDouble()) return null;
  if (kIsWeb) {
    final s = '$v';
    return _digitsOnly.hasMatch(s) ? s : null;
  }
  return v.abs() < 9e18 ? v.toInt().toString() : null;
}

final _digitsOnly = RegExp(r'^-?[0-9]+$');

/// The strict reading: ASCII digits, plain or grouped by commas or by
/// single spaces (85,000 · 4,50,000 · 85 000), an optional sign, an
/// optional decimal part; for money an optional "Rs", "Rs." or "PKR" in
/// front and "/-" behind. A hexadecimal whole number up to 2^53 - 1
/// ("0x10"), which the screens' `int.tryParse` has always read, is read
/// as its value, so it saves as today and the line says the value
/// (B-S2-1). Anything else is unreadable.
class _StrictReading {
  const _StrictReading(
      {this.sign = '',
      this.digits = '',
      this.fraction = '',
      this.readable = false,
      this.tooLong = false});

  final String sign;
  final String digits;
  final String fraction;
  final bool readable;
  final bool tooLong;

  bool get hasFraction => fraction.replaceAll('0', '').isNotEmpty;

  /// True when [saved] is exactly the number read: a whole number digit
  /// for digit, a decimal as a double (at most 15 significant digits).
  bool saves(num? saved) {
    if (!readable || tooLong || saved == null) return false;
    if (!hasFraction) {
      final whole = digits.isEmpty ? '0' : digits;
      return _wholeDigits(saved) ==
          (sign == '-' && whole != '0' ? '-$whole' : whole);
    }
    return double.parse('${sign == '-' ? '-' : ''}$digits.$fraction') ==
        saved.toDouble();
  }

  static final _hex = RegExp(r'^0[xX]([0-9a-fA-F]+)$');
  static final _prefix = RegExp(r'^(?:rs\.?|pkr)\s*', caseSensitive: false);
  static final _plain = RegExp(r'^[0-9]+$');
  static final _commas = RegExp(r'^[0-9]{1,3}(?:,[0-9]{2,3})*,[0-9]{3}$');
  static final _spaces = RegExp(r'^[0-9]{1,3}(?: [0-9]{2,3})* [0-9]{3}$');
  static final _fraction = RegExp(r'^[0-9]*$');

  static _StrictReading of(String typed, NumberKind kind) {
    var s = typed;
    if (kind == NumberKind.money) {
      s = s.replaceFirst(_prefix, '');
      if (s.endsWith('/-')) s = s.substring(0, s.length - 2).trimRight();
    }
    var sign = '';
    if (s.startsWith('+') || s.startsWith('-')) {
      sign = s[0];
      s = s.substring(1);
    }
    const unreadable = _StrictReading();
    final hex = _hex.firstMatch(s);
    if (hex != null) {
      // Read exactly up to 2^53 - 1 (0x1FFFFFFFFFFFFF) on every platform;
      // a longer hex number is unreadable, and stops.
      final h = hex[1]!.replaceFirst(RegExp('^0+(?=.)'), '');
      if (h.length > 14 || (h.length == 14 && h.compareTo('2') >= 0)) {
        return unreadable;
      }
      return _StrictReading(
        sign: sign,
        digits: int.parse(h, radix: 16).toString(),
        readable: true,
      );
    }
    final parts = s.split('.');
    if (parts.length > 2) return unreadable;
    final whole = parts[0];
    final fraction = parts.length == 2 ? parts[1] : '';
    if (!_fraction.hasMatch(fraction)) return unreadable;
    if (!(_plain.hasMatch(whole) ||
        _commas.hasMatch(whole) ||
        _spaces.hasMatch(whole))) {
      return unreadable;
    }
    var digits = whole.replaceAll(RegExp('[, ]'), '');
    digits = digits.replaceFirst(RegExp(r'^0+(?=[0-9])'), '');
    final significant = digits.length +
        fraction.replaceFirst(RegExp(r'0+$'), '').length;
    final read = _StrictReading(
        sign: sign, digits: digits, fraction: fraction, readable: true);
    return _StrictReading(
      sign: sign,
      digits: digits,
      fraction: fraction,
      readable: true,
      // Only a decimal is limited: a whole number is compared digit for
      // digit at any length.
      tooLong: read.hasFraction && significant > kNumberMaxDigits,
    );
  }
}

/// One box: its name, its controller and the screen's own parse.
class NumberBox {
  const NumberBox(
    this.name,
    this.controller, {
    required this.screenParse,
    this.kind = NumberKind.money,
    this.zeroNote = '',
  });

  /// Short name used where several boxes share one line ("Selling").
  final String name;
  final TextEditingController controller;
  final num? Function(String text) screenParse;
  final NumberKind kind;
  final String zeroNote;

  NumberReading read() => readTypedNumber(controller.text,
      screenParse: screenParse, kind: kind, zeroNote: zeroNote);
}

/// True when every box would save what was typed.
bool numbersAgree(Iterable<NumberBox> boxes) =>
    boxes.every((b) => b.read().agrees);

/// Today's TextField, unchanged (label, helper, keyboard), with the
/// read-back line under it.
class CheckedNumberField extends StatelessWidget {
  const CheckedNumberField({
    super.key,
    required this.box,
    this.decoration = const InputDecoration(isDense: true),
    this.keyboardType = TextInputType.number,
    this.enabled = true,
  });

  final NumberBox box;
  final InputDecoration decoration;
  final TextInputType keyboardType;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
              controller: box.controller,
              enabled: enabled,
              keyboardType: keyboardType,
              decoration: decoration),
          ListenableBuilder(
            listenable: box.controller,
            builder: (_, _) => _ReadBackLine(box.read()),
          ),
        ],
      );
}

/// The read-back for boxes too narrow to carry their own (the service
/// dialog's three-box row): one line for the boxes that agree, and one
/// line per box that stops, naming it.
class NumberReadBack extends StatelessWidget {
  const NumberReadBack(this.boxes, {super.key});

  final List<NumberBox> boxes;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([for (final b in boxes) b.controller]),
        builder: (_, _) {
          final read = [for (final b in boxes) (b, b.read())];
          final agreeing = [
            for (final (b, r) in read)
              if (r.agrees)
                '${b.name.toLowerCase()} '
                    '${r.line.replaceFirst('Will be saved as ', '')}',
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (agreeing.isNotEmpty)
                _ReadBackLine(NumberReading(
                    typed: '',
                    saved: null,
                    agrees: true,
                    line: 'Will be saved as: ${agreeing.join(', ')}')),
              for (final (b, r) in read)
                if (!r.agrees)
                  _ReadBackLine(NumberReading(
                      typed: r.typed,
                      saved: r.saved,
                      agrees: false,
                      line: '${b.name}: ${r.line}')),
            ],
          );
        },
      );
}

class _ReadBackLine extends StatelessWidget {
  const _ReadBackLine(this.r);
  final NumberReading r;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: r.agrees
            ? Text(r.line, style: AppType.bodySmall(color: cc.textSecondary))
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.error_outline, size: 15, color: cc.error),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(r.line,
                        style: AppType.bodySmall(color: cc.error))),
              ]),
      );
}
