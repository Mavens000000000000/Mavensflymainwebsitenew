/// One phone validator, because Twilio only delivers to one format.
///
/// ── WHAT WENT WRONG ────────────────────────────────────────────────────
///
/// Two numbers found on production on 23 August 2026:
///
///   03174398143   a staff mobile in Pakistani local format. Looks
///                 completely normal to a Pakistani reader, and Twilio
///                 cannot deliver to it. It sat there for weeks looking
///                 valid.
///   6546546545    typed into a booking's WhatsApp field. Ten digits, no
///                 country code, not a real number at all, stored raw.
///
/// Neither field validated anything. `Party.normalisePhone` exists but is
/// a MATCHING key — the last ten digits, so that +92 300 1234567 and
/// 03001234567 are recognised as one customer. That is a different job
/// from "can this be sent to", and using it as one is how an
/// undeliverable number passes for a good one.
///
/// ── THE RULE ───────────────────────────────────────────────────────────
///
/// Store E.164 or store nothing. Offer to fix what is recognisably a
/// Pakistani number written the local way; refuse what cannot be fixed
/// rather than guessing a country onto it.
///
/// `6546546545` is refused deliberately. The server's own
/// `normalizePhone` would have turned it into `+6546546545` — eleven
/// characters, long enough to pass its length check, and a number in no
/// country. A validator that invents a country code is worse than none,
/// because it produces something that looks checked.
library;

/// What a phone field holds after checking it.
class PhoneCheck {
  const PhoneCheck._(this.e164, this.problem, {this.wasNormalised = false});

  /// Deliverable, already E.164.
  const PhoneCheck.ok(String e164) : this._(e164, '');

  /// Deliverable after fixing a local format. [e164] is what to store.
  const PhoneCheck.fixed(String e164)
      : this._(e164, '', wasNormalised: true);

  /// Not deliverable, and not fixable. [problem] says why, in words an
  /// operator can act on.
  const PhoneCheck.bad(String problem) : this._('', problem);

  /// Empty is not an error — most phone fields are optional. It is
  /// simply not a number, so it is not valid either.
  static const PhoneCheck empty = PhoneCheck._('', '');

  /// The number to store. Empty when there is nothing deliverable.
  final String e164;

  /// Empty when there is nothing to complain about.
  final String problem;

  /// True when [e164] differs from what the operator typed, so the UI
  /// can say "saved as +92…" rather than silently rewriting it.
  final bool wasNormalised;

  bool get isValid => e164.isNotEmpty;
  bool get isEmpty => e164.isEmpty && problem.isEmpty;
}

/// Checks — and where it safely can, fixes — one phone number.
///
/// Pakistani local formats are normalised because they are what this
/// business is typed in all day. Every other country must be written in
/// full, with its `+`, because guessing is how `+6546546545` happens.
PhoneCheck checkPhone(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return PhoneCheck.empty;

  // Keep digits, and a `+` only where it belongs — at the front.
  final plus = trimmed.startsWith('+');
  var digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) {
    return const PhoneCheck.bad(
        'That is not a phone number — there are no digits in it.');
  }

  // 0092… is the same as +92…
  if (digits.startsWith('00')) {
    digits = digits.substring(2);
    return _finish(digits, normalised: true);
  }

  if (plus) return _finish(digits, normalised: false);

  // ── Pakistani local shapes, the two this office actually types ──────
  //
  // 03XXXXXXXXX — eleven digits, the way every Pakistani mobile is
  // written on a form. 3XXXXXXXXX — the same with the leading zero
  // dropped, which is what happens when a spreadsheet reads it as a
  // number.
  if (RegExp(r'^03\d{9}$').hasMatch(digits)) {
    return PhoneCheck.fixed('+92${digits.substring(1)}');
  }
  if (RegExp(r'^3\d{9}$').hasMatch(digits)) {
    return PhoneCheck.fixed('+92$digits');
  }
  if (RegExp(r'^92[13]\d{9}$').hasMatch(digits)) {
    return PhoneCheck.fixed('+$digits');
  }

  // Anything else without a `+` has no country in it, and this function
  // will not invent one.
  return PhoneCheck.bad(
      'Add the country code, starting with + — for example '
      '+92 300 1234567. A number without one cannot be delivered to, '
      'however right it looks.');
}

PhoneCheck _finish(String digits, {required bool normalised}) {
  // E.164: up to fifteen digits, and a country code never starts at 0.
  if (digits.length < 8 || digits.length > 15) {
    return PhoneCheck.bad(
        'A full international number is 8 to 15 digits after the +. '
        'That one has ${digits.length}.');
  }
  if (digits.startsWith('0')) {
    return const PhoneCheck.bad(
        'No country code begins with 0 — drop it, or write the number '
        'in full starting with +.');
  }
  final e164 = '+$digits';
  return normalised ? PhoneCheck.fixed(e164) : PhoneCheck.ok(e164);
}

/// For a `TextFormField`'s validator, or any "is this ready to save"
/// check. Null means fine — including empty, when [required] is false.
String? phoneFieldError(String raw, {bool required = false}) {
  final c = checkPhone(raw);
  if (c.isEmpty) {
    return required ? 'A number is needed here.' : null;
  }
  return c.problem.isEmpty ? null : c.problem;
}

/// What to store, given what was typed. Empty when it is not
/// deliverable — never the raw text, because a field that holds an
/// undeliverable number is a field that lies to every send path.
String phoneToStore(String raw) => checkPhone(raw).e164;
