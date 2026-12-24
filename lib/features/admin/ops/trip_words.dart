/// What the words of a service tell of a transfer that has no facts of
/// its own (owner, 23 Dec 2026: "many transport details were entered, and
/// Transport dispatch shows none").
///
/// The transport line of an invoice stands on its booking as one
/// sentence:
///
///     Transport · Jeddah Airport › Makkah hotel · HiAce · 10 Jan 2027 · 6 persons
///
/// and the board looked only at the boxes of the booking form, so a sold
/// transfer stood on no day at all. This reads the sentence.
///
/// It never guesses. What the words do not say stays unknown, words that
/// cannot be told apart are the route as they stand, "20 Jan" without its
/// year is no day, and a price is never repeated: the board shows no
/// money.
///
/// Twin of `wordsOf` in functions/invoice-transfers.js, which puts the
/// same facts on the booking itself. Both answer the `words` of
/// tool/rules/transfers.fixtures.json; a change here is a change there.
library;

import 'package:flutter/foundation.dart' show immutable;

import 'ops_time.dart';

/// The facts in the words of one transport line, each empty when the
/// words do not say it.
@immutable
class TripWords {
  const TripWords(
      {this.day, this.route = '', this.vehicle = '', this.persons});

  final OpsDay? day;
  final String route, vehicle;
  final int? persons;
}

const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', //
  'nov', 'dec',
];
const _month = '(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*';
const _aDay = r'\d{1,2} ' '$_month' r' \d{4}|\d{4}-\d{2}-\d{2}';

/// "x 1 @ SAR 350", "Rs 22,000/-", "350 SAR": what a price looks like.
/// "\x40" is the at sign: no text of the board code holds one, not even
/// a pattern (design 6.4 item 10).
final _prices = [
  RegExp(
      r'(?:\s+x\s*1)?\s*\x40\s*(?:[A-Z]{2,3}\.?\s*)?\d[\d,]*(?:\.\d+)?(?![\d:.,]|\s*[ap]m\b)(?:/-)?',
      caseSensitive: false),
  RegExp(
      r'\b(?:PKR|SAR|USD|AED|EUR|GBP|SR|Rs\.?)\s*\d[\d,]*(?:\.\d+)?(?:/-)?',
      caseSensitive: false),
  RegExp(r'\b\d[\d,]*(?:\.\d+)?\s*(?:PKR|SAR|USD|AED|EUR|GBP|SR|Rs)\b',
      caseSensitive: false),
  RegExp(r'\b\d[\d,]*\s*/-'),
];
final _loose = RegExp(r'[\s,;:\x40–—-]+$');
final _spaces = RegExp(r'\s{2,}');

/// The words of a line without their price.
String wordsWithoutPrice(String title) {
  var s = title.trim();
  for (final p in _prices) {
    s = s.replaceAll(p, '');
  }
  return [
    for (final part in s.split(' · '))
      if (part.replaceAll(_spaces, ' ').replaceAll(_loose, '').trim()
          case final p when p.isNotEmpty)
        p,
  ].join(' · ');
}

final _onlyDays = RegExp('^(?:$_aDay)(?:\\s*(?:›|\u2192|–|-|to)\\s*(?:$_aDay))?\$',
    caseSensitive: false);
final _firstDay = RegExp('(?<![\\d-])($_aDay)(?![\\d-])', caseSensitive: false);
final _people = RegExp(
    r'^(\d{1,3}) (?:persons?|travellers?|passengers?|guests?|pax)\b',
    caseSensitive: false);

/// "2 vehicles (per vehicle)": a count, and no place.
final _counted = RegExp(r'^\d{1,3} [a-z]+(?: \([^)]*\))?$', caseSensitive: false);
final _vehicles = RegExp(r'^(\d{1,2}) vehicles?\b', caseSensitive: false);
final _head = RegExp(r'^transport$', caseSensitive: false);
final _headMark = RegExp(r'^transport\s*[:·–—-]\s*', caseSensitive: false);
final _headWord = RegExp(r'^[Tt]ransport(?:\s+(?=[A-Z0-9])|$)');
final _written = RegExp(r'^(\d{1,2}) ([A-Za-z]{3})[a-z]* (\d{4})$');

OpsDay? _dayOf(String? words) {
  if (words == null) return null;
  final m = _written.firstMatch(words);
  if (m == null) return OpsDay.tryParse(words);
  final month = _months.indexOf(m[2]!.toLowerCase()) + 1;
  String two(int n) => n.toString().padLeft(2, '0');
  return OpsDay.tryParse('${m[3]}-${two(month)}-${two(int.parse(m[1]!))}');
}

/// Whether the words bill one person ("Transport · ADEEL SAMPLE ·
/// Passport …"), which is no transfer.
bool wordsBillOnePerson(String title) =>
    title.toLowerCase().contains(' · passport ');

/// How many vehicles, said only when it is not one: `HiAce × 2`.
String vehiclesWords(String vehicle, int n) => n < 2 || n > 99
    ? vehicle
    : vehicle.isEmpty
        ? '$n vehicles'
        : '$vehicle × $n';

/// The lines read so far: the board goes through every booking again each
/// minute, and a line always reads the same.
final _known = <String, TripWords>{};

/// What the words of a transport line tell. Two words before the day are
/// the route and the vehicle, as the invoice form writes them; anything
/// else is the route as it stands, because nobody can tell the parts of
/// it apart.
TripWords tripWordsOf(String title) {
  if (_known.length > 5000) _known.clear();
  return _known[title] ??= _wordsOf(title);
}

TripWords _wordsOf(String title) {
  final words = wordsWithoutPrice(title);
  final day = _dayOf(_firstDay.firstMatch(words)?[1]);
  final parts = words.split(' · ');
  if (parts.length < 2 || !_head.hasMatch(parts.first)) {
    return TripWords(
        day: day,
        route: words
            .replaceFirst(_headMark, '')
            .replaceFirst(_headWord, '')
            .trim());
  }
  final told = <String>[];
  var over = false;
  int? persons;
  var vehicles = 1;
  for (final p in parts.skip(1)) {
    final n = int.tryParse(_people.firstMatch(p)?[1] ?? '');
    if (n != null && n > 0) persons ??= n;
    vehicles = int.tryParse(_vehicles.firstMatch(p)?[1] ?? '') ?? vehicles;
    if (n != null || _onlyDays.hasMatch(p) || _counted.hasMatch(p)) {
      over = true;
    } else if (!over) {
      told.add(p);
    }
  }
  final two = told.length == 2;
  return TripWords(
    day: day,
    route: two ? told.first : told.join(' · '),
    vehicle: vehiclesWords(two ? told.last : '', vehicles),
    persons: persons,
  );
}

/// The names of the people on a service, one each: what follows " · ", a
/// passport number and anything that looks like one are cut. A passport
/// number never reaches a board.
List<String> passengerNames(Object? travellers) {
  final out = <String>[];
  for (final line in '${travellers ?? ''}'.split('\n')) {
    final name = line
        .split(' · ')
        .first
        .replaceFirst(RegExp(r'\bpassport\b.*$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(?=\w*\d)\w{6,}\b'), '')
        .replaceAll(RegExp(r'^[\s,;:-]+|[\s,;:-]+$'), '')
        .trim();
    if (name.isNotEmpty && !out.contains(name)) out.add(name);
  }
  return out;
}
