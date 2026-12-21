// The words Flutter writes itself, in the eight languages the app offers.
//
// lib/core/i18n/flutter_words.dart hands Flutter only those eight, because the
// full pack is about eighty languages in the first file a browser downloads.
// Nothing may read differently for it: every date, number and time below is
// written by both packs and compared, and the class behind the words is the
// same one.
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:mavensfly/core/i18n/app_lang.dart';
import 'package:mavensfly/core/i18n/flutter_words.dart';

/// One of each month and of each weekday, at times on both sides of noon.
final _days = [
  for (var i = 0; i < 24; i++) DateTime(2026, 1 + i, 1 + i, i, (i * 7) % 60),
];

Future<List<String>> _written(
    Locale locale, List<LocalizationsDelegate<dynamic>> pack) async {
  final m = await pack[0].load(locale) as MaterialLocalizations;
  final w = await pack[1].load(locale) as WidgetsLocalizations;
  final c = await pack[2].load(locale) as CupertinoLocalizations;
  return [
    '${m.runtimeType} ${w.runtimeType} ${c.runtimeType}',
    '${w.textDirection} ${m.scriptCategory} ${m.firstDayOfWeekIndex}',
    '${m.narrowWeekdays} ${m.cancelButtonLabel} ${w.copyButtonLabel} '
        '${c.todayLabel} ${c.datePickerDateOrder} ${c.datePickerDateTimeOrder}',
    for (final n in [0, 7, 1234567]) m.formatDecimal(n),
    for (final d in _days) ...[
      m.formatYear(d),
      m.formatCompactDate(d),
      m.formatShortDate(d),
      m.formatMediumDate(d),
      m.formatFullDate(d),
      m.formatMonthYear(d),
      m.formatShortMonthDay(d),
      '${m.parseCompactDate(m.formatCompactDate(d))}',
      m.formatTimeOfDay(TimeOfDay.fromDateTime(d)),
      m.formatTimeOfDay(TimeOfDay.fromDateTime(d), alwaysUse24HourFormat: true),
      c.datePickerYear(d.year),
      c.datePickerMonth(d.month),
      c.datePickerStandaloneMonth(d.month),
      c.datePickerDayOfMonth(d.day, d.weekday),
      c.datePickerMediumDate(d),
      c.datePickerHour(d.hour),
      c.datePickerMinute(d.minute),
      '${c.datePickerMinuteSemanticsLabel(d.minute)}',
      c.timerPickerHour(d.hour),
      c.timerPickerMinute(d.minute),
      c.timerPickerSecond(d.minute),
    ],
  ];
}

/// Dates that name no language, which is how the app writes nearly all of its
/// own: invoices, receipts, statements.
List<String> _plainDates() => [
      for (final d in _days)
        for (final p in ['d MMM yyyy', 'EEE, d MMMM y', 'dd/MM/yyyy h:mm a'])
          DateFormat(p).format(d),
      for (final d in _days) DateFormat.yMMMd().format(d),
    ];

void main() {
  test('every language writes what Flutter\'s full pack writes', () async {
    const full = <LocalizationsDelegate<dynamic>>[
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ];
    // The app's pack first, and written out in full before Flutter's is
    // touched: the two share one table of month names, and Flutter's would
    // fill in anything missing from ours.
    final ours = <String, List<String>>{
      for (final l in appLocales)
        l.languageCode: await _written(l, appLocalizationsDelegates),
    };
    final oursPlain = _plainDates();

    expect(ours.keys, AppLang.values.map((l) => l.name));
    for (final l in appLocales) {
      expect(ours[l.languageCode], await _written(l, full),
          reason: l.languageCode);
    }
    expect(oursPlain, _plainDates());
    expect(ours.values.map((w) => w.first).toSet(), hasLength(8),
        reason: 'each language has its own words');
  });

  testWidgets('the date picker opens in every language, the right way round',
      (tester) async {
    for (final lang in AppLang.values) {
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(lang),
        locale: Locale(lang.name),
        supportedLocales: appLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDatePicker(
                context: context,
                firstDate: DateTime(2026),
                lastDate: DateTime(2027),
                initialDate: DateTime(2026, 12, 22)),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: lang.name);
      final picker = find.byType(DatePickerDialog);
      expect(picker, findsOneWidget, reason: lang.name);
      expect(Directionality.of(tester.element(picker)),
          lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
          reason: lang.name);
    }
  });

  test('the full pack is not in the app', () {
    final users = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            RegExp(r'Global(Material|Widgets|Cupertino)Localizations\.'
                    r'delegates?\b')
                .hasMatch(f
                    .readAsLinesSync()
                    .where((l) => !l.trimLeft().startsWith('//'))
                    .join('\n')))
          f.path,
    ];
    expect(users, isEmpty,
        reason: 'use appLocalizationsDelegates: the full pack adds about '
            'eighty languages to the first file');
  });
}
