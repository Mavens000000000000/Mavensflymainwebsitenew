/// Flutter's own words, in the languages this app offers.
///
/// Flutter writes some words itself: the date picker, "Cancel", "Select all",
/// and which way a line runs. It ships them in about eighty languages, and
/// GlobalMaterialLocalizations.delegate puts every one of them in the first
/// file a browser downloads. The delegates below use Flutter's own classes for
/// the languages in [AppLang] and nothing else: the same words, the same dates
/// and the same direction, in a smaller first file.
///
/// Adding a language to [AppLang] stops this file compiling until it is in the
/// three lists below. Its month names come from tool/gen_date_words.py.
/// test/flutter_words_test.dart compares every language with Flutter's full
/// pack.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_custom.dart';
import 'package:intl/intl.dart' as intl;

import 'app_lang.dart';
import 'date_words.dart';

/// For MaterialApp.supportedLocales.
final List<Locale> appLocales = [
  for (final l in AppLang.values) Locale(l.name),
];

/// For MaterialApp.localizationsDelegates.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  _Words<MaterialLocalizations>(_material),
  _Words<WidgetsLocalizations>(_widgets),
  _Words<CupertinoLocalizations>(_cupertino),
];

class _Words<T> extends LocalizationsDelegate<T> {
  const _Words(this._of);

  final T Function(AppLang) _of;

  @override
  bool isSupported(Locale locale) =>
      AppLang.values.any((l) => l.name == locale.languageCode);

  @override
  Future<T> load(Locale locale) =>
      SynchronousFuture<T>(_of(AppLang.values.byName(locale.languageCode)));

  @override
  bool shouldReload(_Words<T> old) => false;
}

WidgetsLocalizations _widgets(AppLang lang) => switch (lang) {
      AppLang.en => const WidgetsLocalizationEn(),
      AppLang.ur => const WidgetsLocalizationUr(),
      AppLang.ar => const WidgetsLocalizationAr(),
      AppLang.tr => const WidgetsLocalizationTr(),
      AppLang.id => const WidgetsLocalizationId(),
      AppLang.ms => const WidgetsLocalizationMs(),
      AppLang.bn => const WidgetsLocalizationBn(),
      AppLang.fr => const WidgetsLocalizationFr(),
    };

MaterialLocalizations _material(AppLang lang) {
  _loadDates();
  final words = switch (lang) {
    AppLang.en => MaterialLocalizationEn.new,
    AppLang.ur => MaterialLocalizationUr.new,
    AppLang.ar => MaterialLocalizationAr.new,
    AppLang.tr => MaterialLocalizationTr.new,
    AppLang.id => MaterialLocalizationId.new,
    AppLang.ms => MaterialLocalizationMs.new,
    AppLang.bn => MaterialLocalizationBn.new,
    AppLang.fr => MaterialLocalizationFr.new,
  };
  final l = lang.name;
  return words(
    fullYearFormat: intl.DateFormat.y(l),
    compactDateFormat: intl.DateFormat.yMd(l),
    shortDateFormat: intl.DateFormat.yMMMd(l),
    mediumDateFormat: intl.DateFormat.MMMEd(l),
    longDateFormat: intl.DateFormat.yMMMMEEEEd(l),
    yearMonthFormat: intl.DateFormat.yMMMM(l),
    shortMonthDayFormat: intl.DateFormat.MMMd(l),
    decimalFormat: intl.NumberFormat.decimalPattern(l),
    twoDigitZeroPaddedFormat: intl.NumberFormat('00', l),
  );
}

CupertinoLocalizations _cupertino(AppLang lang) {
  _loadDates();
  final words = switch (lang) {
    AppLang.en => CupertinoLocalizationEn.new,
    AppLang.ur => CupertinoLocalizationUr.new,
    AppLang.ar => CupertinoLocalizationAr.new,
    AppLang.tr => CupertinoLocalizationTr.new,
    AppLang.id => CupertinoLocalizationId.new,
    AppLang.ms => CupertinoLocalizationMs.new,
    AppLang.bn => CupertinoLocalizationBn.new,
    AppLang.fr => CupertinoLocalizationFr.new,
  };
  final l = lang.name;
  return words(
    fullYearFormat: intl.DateFormat.y(l),
    dayFormat: intl.DateFormat.d(l),
    weekdayFormat: intl.DateFormat.E(l),
    mediumDateFormat: intl.DateFormat.MMMEd(l),
    singleDigitHourFormat: intl.DateFormat('HH', l),
    singleDigitMinuteFormat: intl.DateFormat.m(l),
    doubleDigitMinuteFormat: intl.DateFormat('mm', l),
    singleDigitSecondFormat: intl.DateFormat.s(l),
    decimalFormat: intl.NumberFormat.decimalPattern(l),
  );
}

bool _datesLoaded = false;

/// Hands the month and weekday names to the intl package, once. A date that
/// names no language is written in English, as before.
void _loadDates() {
  if (_datesLoaded) return;
  dateWords.forEach((lang, words) => initializeDateFormattingCustom(
      locale: lang, symbols: words, patterns: datePatterns[lang]));
  // Newer Flutter versions write Arabic dates in Arabic-Indic digits, the
  // version that builds the live console does not, and a date typed in the
  // picker on a normal keyboard would be refused. Ordinary digits on both.
  intl.DateFormat.useNativeDigitsByDefaultFor('ar', false);
  _datesLoaded = true;
}
