/// Turns a printed field caption into the name a screen reader should say.
///
/// The form captions on this site are styled in capitals — DEPARTURE
/// CITY, WHATSAPP NUMBER * — because that is the design. Read aloud,
/// that is not what you want:
///
///   * some screen readers spell short all-caps tokens letter by letter
///   * the asterisk that means "required" is announced as "star", or
///     silently dropped, which is worse
///
/// So the printed caption stays exactly as designed and the SPOKEN name
/// is derived from it.
///
/// This exists because Flutter names a text field from its hintText —
/// but only while the field is EMPTY. The name disappears the moment
/// anyone types, and a field that ships pre-filled never has one at all.
/// DEPARTURE CITY, pre-filled with "Lahore, Pakistan", was measured as a
/// real 704x53 input carrying neither an aria-label nor a placeholder.
String spokenLabel(String caption) {
  // Case-fold FIRST. Expanding "*" to "(required)" before this test
  // introduces a lowercase word, so "FULL NAME *" stopped looking
  // all-caps and came out as "FULL NAME (required)" — still shouted.
  var t = caption.replaceAll(' *', '').trim();
  final wasAllCaps = t == t.toUpperCase();
  if (wasAllCaps) {
    t = t.substring(0, 1) + t.substring(1).toLowerCase();
  }
  // The one brand name the lowercasing above flattens.
  t = t.replaceAll('Whatsapp', 'WhatsApp');
  return caption.contains('*') ? '$t (required)' : t;
}
