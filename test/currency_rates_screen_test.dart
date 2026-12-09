// Settings › Currencies and rates (multi-currency step 1, design 4.2,
// 4.3, 4.6 and 6.2).
//
// What these pin:
//  - an owner login on a live table: the band, its four panes, the table
//    with the PKR row, the cards on a phone, the history newest first
//    with its filter, footer and "Show 10 more", who may change rates and
//    the website card;
//  - the 7-day state: a currency not reviewed for 7 days is amber on its
//    status chip, its band pane says "review due", the review pane says
//    "Due now", and the screen raises the weekly in-app bell item;
//  - "Change rates": the dialog prefilled with the rates in force, the
//    live suggestion and "Use suggested", every refusal sentence of the
//    save in the dialog, the 5% check, the exact RateEdit handed to the
//    save, the denied and failure sentences, and the snack for a change,
//    a review and a save that changed only the cushion (design 10.2);
//  - the history export: its headers, a row per currency change with the
//    saver's name and never a login address, and its failure sentence;
//  - each `<reason>` of a failed read, never the error's own text;
//  - the first rates (owner, no table yet): the card, the cushions
//    prefilled, the first-save refusal, the desk's old table and its
//    extra codes, the 5% check against the old table, the exact edit;
//  - a Super Admin record that is not an owner login reads everything
//    and changes nothing;
//  - loading, table error, history error and history empty;
//  - phone (390) and computer (1440) widths, light and dark: no overflow
//    and no line cut short, with the console's own check
//    (RenderParagraph.didExceedMaxLines, test/console_dashboards_test);
//  - Settings: the new first card for live and not-live tables, "Open"
//    swaps the body for this page, back returns, seven chips, the
//    website card's new title and words, and "Open Website display
//    rates" scrolls to it.
//
// Every date is a UTC instant and the screen's clock is injected, so the
// results are the same under TZ=UTC and TZ=Asia/Karachi. The owner login
// is read from kSuperAdminEmails and never written out here.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/design/tokens.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/fx.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/admin_settings.dart';
import 'package:mavensfly/features/admin/currency_rates_screen.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';
import 'package:mavensfly/features/admin/widgets/console_hero.dart';

// ── People ─────────────────────────────────────────────────────────────

// An owner login: the CEO door and the rules know an owner by address.
// Read from the constant, never typed here.
final _owner = StaffMember(
  email: kSuperAdminEmails.first,
  name: 'CEO',
  department: Department.superAdmin,
  role: 'systemAdmin',
);

// A staff record that says Super Admin under a login that is not on the
// owner list: Settings opens for it, the rules refuse its writes.
const _superStaff = StaffMember(
  email: 'super-staff@example.test',
  name: 'Sana',
  department: Department.superAdmin,
  role: 'systemAdmin',
);

// ── The table and its history ─────────────────────────────────────────

/// Tue 8 Dec 2026, 11:00 Pakistan time.
final _now = DateTime.utc(2026, 12, 8, 6);

/// Mon 7 Dec 2026, 10:05 Pakistan time.
const _mon7 = '2026-12-07T05:05:00.000Z';

/// Mon 30 Nov 2026, 10:05 Pakistan time.
const _mon30 = '2026-11-30T05:05:00.000Z';

Map<String, String> _stamp(String at) =>
    {'at': at, 'by': 'owner@example.test', 'byName': 'CEO'};

/// The design's sample table (4.2): SAR 74.92 / 76.50, USD 280.95 /
/// 286.50, AED 76.50 / 78.00, every currency reviewed Mon 7 Dec 10:05
/// unless [reviewed] says otherwise.
Map<String, dynamic> _tableMap({Map<String, String> reviewed = const {}}) =>
    {
      'schema': 1,
      'version': 12,
      'firstRatesAt': '2026-09-21T05:00:00.000Z',
      'updatedAt': _mon7,
      'updatedBy': 'owner@example.test',
      'updatedByName': 'CEO',
      'market': {'SAR': 74.92, 'USD': 280.95, 'AED': 76.5},
      'marketSet': {
        'SAR': _stamp(_mon7),
        'USD': _stamp(_mon7),
        'AED': _stamp(_mon7),
      },
      'agency': {'SAR': 76.5, 'USD': 286.5, 'AED': 78.0},
      'agencySet': {
        'SAR': _stamp(_mon30),
        'USD': _stamp(_mon7),
        'AED': _stamp(_mon30),
      },
      'cushion': {'SAR': 1.5, 'USD': 5.5, 'AED': 1.5},
      'reviewed': {
        for (final c in kRateCurrencies) c: _stamp(reviewed[c] ?? _mon7),
      },
    };

RateTable _live({Map<String, String> reviewed = const {}}) =>
    RateTable.fromMap(_tableMap(reviewed: reviewed));

Map<String, dynamic> _change(
        String code, double? mFrom, double mTo, double? aFrom, double aTo,
        {double? cFrom, double cushion = 1.5}) =>
    {
      'code': code,
      'marketFrom': mFrom,
      'marketTo': mTo,
      'agencyFrom': aFrom,
      'agencyTo': aTo,
      'cushionFrom': cFrom,
      'cushion': cushion,
    };

RateLogEntry _entry(int version, String at, String kind, String reason,
        List<Map<String, dynamic>> changes,
        {String note = ''}) =>
    RateLogEntry.fromMap({
      'id': 'r${version.toString().padLeft(4, '0')}',
      'version': version,
      'at': at,
      'by': 'owner@example.test',
      'byName': 'CEO',
      'kind': kind,
      'reason': reason,
      'note': note,
      'changes': changes,
    });

/// Twelve saves, oldest first as stored: the first rates (Mon 21 Sep),
/// nine weekly riyal reviews, a riyal change on Mon 30 Nov 09:55 and
/// one on Mon 7 Dec 10:05.
final _history = <RateLogEntry>[
  _entry(1, '2026-09-21T05:00:00.000Z', 'first', 'First rates', [
    _change('SAR', null, 73.8, null, 75.5),
    _change('USD', null, 280.95, null, 286.5, cushion: 5.5),
    _change('AED', null, 76.5, null, 78.0),
  ]),
  for (var i = 0; i < 9; i++)
    _entry(2 + i, DateTime.utc(2026, 9, 28 + 7 * i, 5).toIso8601String(),
        'review', 'Weekly review', [
      _change('SAR', 73.8, 73.8, 75.5, 75.5, cFrom: 1.5),
    ]),
  _entry(11, '2026-11-30T04:55:00.000Z', 'change', 'Weekly review', [
    _change('SAR', 73.8, 74.8, 75.5, 76.5, cFrom: 1.5),
  ], note: 'Riyal up. ROE raised to keep the Rs 1.50 cushion.'),
  _entry(12, _mon7, 'change', 'Weekly review', [
    _change('SAR', 74.8, 74.92, 76.5, 76.5, cFrom: 1.5),
  ], note: 'Bank rate sheet of 7 Dec.'),
];

/// What the save writes for [edit] on [table]: the entry of the pure
/// decision, so the snack is chosen from a real entry.
RateLogEntry _entryFor(RateTable table, RateEdit edit) {
  final out = applyRateEdit(table, edit,
      by: 'owner@example.test', byName: 'CEO', now: _now);
  expect(out, isA<RateEditApplied>(),
      reason: out is RateEditRefused ? out.message : '');
  return (out as RateEditApplied).entry;
}

// ── Pumping ────────────────────────────────────────────────────────────

/// A 1440 px window with the console's 248 px menu beside the page.
const _computer = 1440.0 - 248;

/// A phone: the console has no side menu there.
const _phone = 390.0;

void _window(WidgetTester t, double width, [double height = 2400]) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

void _dark() {
  consoleBrightness.value = true;
  addTearDown(() => consoleBrightness.value = false);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  await t.pumpAndSettle();
}

/// A stream that never answers: the read is still on its way.
Stream<T> _pending<T>() {
  final c = StreamController<T>();
  addTearDown(c.close);
  return c.stream;
}

/// The screen as Settings shows it: inside the section's 24 px gutter,
/// under the console's theme for the current brightness.
Widget _app(
  Widget child, {
  StaffMember? me,
  Stream<RateTable>? table,
  Stream<List<RateLogEntry>>? history,
  Stream<FxRates>? legacy,
}) =>
    ProviderScope(
      // A new scope for every pump, and one read each: a failed read is
      // not tried again here (the retry is pinned on its own below).
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        rateTableProvider
            .overrideWith((ref) => table ?? Stream.value(_live())),
        rateHistoryProvider
            .overrideWith((ref) => history ?? Stream.value(_history)),
        legacyDeskRatesProvider.overrideWith(
            (ref) => legacy ?? Stream.value(FxRates.empty)),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Theme(
            data: consoleTheme(cc, Theme.of(context)),
            child: Scaffold(
              backgroundColor: cc.paper,
              body: Padding(padding: const EdgeInsets.all(24), child: child),
            ),
          ),
        ),
      ),
    );

class _Calls {
  final edits = <RateEdit>[];
  final reminded = <(RateTable, DateTime)>[];
  (String, List<String>, List<List<String>>)? exported;
  int back = 0;
  int website = 0;
}

Future<_Calls> _pump(
  WidgetTester t, {
  double width = _computer,
  bool settle = true,
  StaffMember? me,
  Stream<RateTable>? table,
  Stream<List<RateLogEntry>>? history,
  Stream<FxRates>? legacy,
  Future<RateLogEntry> Function(RateEdit edit)? save,
  Future<void> Function(String, List<String>, List<List<String>>)? export,
}) async {
  _window(t, width);
  final calls = _Calls();
  await t.pumpWidget(_app(
    CurrencyRatesScreen(
      onBack: () => calls.back++,
      onOpenWebsiteRates: () => calls.website++,
      saveEdit: (edit) {
        calls.edits.add(edit);
        return save == null
            ? Future.value(_entryFor(_live(), edit))
            : save(edit);
      },
      exportHistory: export ??
          (name, headers, rows) async =>
              calls.exported = (name, headers, rows),
      remind: (table, now) async => calls.reminded.add((table, now)),
      clock: () => _now,
    ),
    me: me ?? _owner,
    table: table,
    history: history,
    legacy: legacy,
  ));
  if (settle) {
    await _settle(t);
  } else {
    // A spinner never settles.
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
  }
  return calls;
}

/// No text on screen was cut short, and nothing overflowed.
void _nothingCut(WidgetTester t) {
  for (final p in t.allRenderObjects.whereType<RenderParagraph>()) {
    expect(p.didExceedMaxLines, isFalse,
        reason: 'cut short: "${p.text.toPlainText()}"');
  }
  expect(t.takeException(), isNull);
}

/// A button by its label, whatever its kind (`FilledButton.icon` is a
/// subtype of FilledButton, not a FilledButton).
Finder _button<T extends Widget>(String label) =>
    find.ancestor(of: find.text(label), matching: find.bySubtype<T>());

/// A history filter option.
Finder _filter(String label) => find.descendant(
    of: find.byType(SegmentedFilter), matching: find.text(label));

Finder get _dialog => find.byType(AlertDialog);

/// The dialog's text fields: market, cushion, agency, reason, note.
Finder _dialogField(int i) =>
    find.descendant(of: _dialog, matching: find.byType(TextField)).at(i);

String _fieldText(WidgetTester t, Finder f) =>
    t.widget<TextField>(f).controller!.text;

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _openChange(WidgetTester t) async {
  await _tap(t, _button<FilledButton>('Change rates'));
  expect(find.widgetWithText(AlertDialog, 'Change rates'), findsOneWidget);
}

Future<void> _type(WidgetTester t, int field, String text) async {
  await t.enterText(_dialogField(field), text);
  await t.pump();
}

Future<void> _saveDialog(WidgetTester t) =>
    _tap(t, _button<FilledButton>('Save new rate'));

/// The (first) status chip whose label is [text], as drawn (chips are
/// capitals).
StatusPill _pill(WidgetTester t, String text) => t.widget<StatusPill>(
    find.ancestor(of: find.text(text).first, matching: find.byType(StatusPill)));

void main() {
  group('an owner login, a live table', () {
    testWidgets('the band, its four panes and the buttons', (t) async {
      await _pump(t);

      expect(find.text('SETTINGS'), findsOneWidget);
      expect(find.text('Currencies and rates'), findsOneWidget);
      expect(
          find.text('One rate table for the whole system. Every change is '
              'kept.'),
          findsOneWidget);
      expect(find.text('Rates in force on Tuesday, 8 December 2026'),
          findsOneWidget);
      expect(_button<FilledButton>('Change rates'),
          findsOneWidget);
      expect(_button<OutlinedButton>('Export history'),
          findsOneWidget);

      Finder pane(String label) =>
          find.ancestor(of: find.text(label), matching: find.byType(HeroStat));
      void expectPane(String label, String value, String caption) {
        expect(find.descendant(of: pane(label), matching: find.text(value)),
            findsOneWidget,
            reason: label);
        expect(
            find.descendant(of: pane(label), matching: find.text(caption)),
            findsOneWidget,
            reason: label);
      }

      expect(find.byType(HeroStat), findsNWidgets(4));
      expectPane('SAR · AGENCY ROE', '76.50', 'Market rate 74.92');
      expectPane('USD · AGENCY ROE', '286.50', 'Market rate 280.95');
      expectPane('AED · AGENCY ROE', '78.00', 'Market rate 76.50');
      expectPane('NEXT WEEKLY REVIEW', '14 Dec',
          'Monday. Last review Mon 7 Dec, 10:05');

      // On a computer the panes sit two to a row, beside the title.
      final sar = t.getRect(pane('SAR · AGENCY ROE'));
      final usd = t.getRect(pane('USD · AGENCY ROE'));
      final aed = t.getRect(pane('AED · AGENCY ROE'));
      expect(usd.top, sar.top);
      expect(usd.left, greaterThan(sar.right));
      expect(aed.top, greaterThan(sar.bottom));
      expect(sar.left,
          greaterThan(t.getRect(find.text('Currencies and rates')).right));

      // No read-only notice for an owner login.
      expect(find.textContaining('Only the owner accounts can change'),
          findsNothing);
      _nothingCut(t);
    });

    testWidgets('rates in force: the table, the PKR row and the footer',
        (t) async {
      await _pump(t);

      for (final h in [
        'Currency',
        'Market rate · for costs',
        'Agency ROE · for prices',
        'Gap',
        'Status',
      ]) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
      expect(find.text('Rates in force'), findsOneWidget);
      expect(
          find.text('PKR for one unit. A new rate applies from the minute '
              'it is saved.'),
          findsOneWidget);
      for (final s in [
        'Saudi riyal',
        'PKR for 1 SAR',
        'US dollar',
        'PKR for 1 USD',
        'UAE dirham',
        'PKR for 1 AED',
        '74.92',
        '280.95',
        '286.50',
        'Rs 1.58',
        '2.1% cushion',
        'Rs 5.55',
        'Rs 1.50',
        'Pakistani rupee',
        'Books are in rupees',
        'None',
        'BASE CURRENCY',
      ]) {
        expect(find.text(s), findsWidgets, reason: s);
      }
      expect(find.text('2.0% cushion'), findsNWidgets(2));
      // Market rates since Mon 7 Dec; the SAR and AED ROE since Mon 30 Nov.
      expect(find.text('since Mon 7 Dec'), findsNWidgets(4));
      expect(find.text('since Mon 30 Nov'), findsNWidgets(2));
      expect(find.text('REVIEWED MON 7 DEC'), findsNWidgets(3));
      expect(_pill(t, 'BASE CURRENCY').color, cc.textSecondary);
      expect(
          find.text('A new rate never changes a saved quotation, a confirmed '
              'booking, an invoice or a bill.'),
          findsOneWidget);
      // The picture's second sentence waits for steps 2-3.
      expect(find.textContaining('They keep the rate they were made with'),
          findsNothing);
      _nothingCut(t);
    });

    testWidgets('the two numbers explained, who may change them, the website',
        (t) async {
      await _pump(t);

      for (final s in [
        'Two numbers for each currency, each with one job. Customers '
            'always pay the PKR total.',
        'Market rate: what one unit costs us',
        "From the bank's rate sheet. Used for supplier costs and bills on "
            'the procurement desk. Later also for invoices in dirhams or '
            'dollars and the month-end check.',
        'Agency ROE: what we charge customers',
        'Market rate plus your cushion, rounded up to the next Rs 0.50. '
            "Used for prices: new quotations and the desk's customer prices. "
            'Later also booking lines and rupee invoices.',
        'Who may change rates',
        'Today: the owner accounts change both numbers.',
        'Once the new database rules are published: agency ROE, you or one '
            'deputy you name; market rate, you or the accounts manager.',
        'Everyone else: can see the rates, cannot change them.',
        'Every change is kept with who, when and why.',
        'Website "≈" prices stay separate',
        'Visitors can switch the website to see rough prices in other '
            'currencies. Those display rates are not money. They keep their '
            'own small table, in Settings › Website display rates.',
      ]) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      // On a computer: the rates on the left two thirds, who may change
      // them on the right third.
      final rates = t.getRect(find.text('Rates in force'));
      final who = t.getRect(find.text('Who may change rates'));
      expect(who.left, greaterThan(rates.right));
      _nothingCut(t);
    });

    testWidgets('back to Settings, and to its website display rates',
        (t) async {
      final calls = await _pump(t);
      await _tap(t, _button<TextButton>('Settings'));
      expect(calls.back, 1);
      await _tap(
          t, find.widgetWithText(TextButton, 'Open Website display rates'));
      expect(calls.website, 1);
    });
  });

  group('the history', () {
    testWidgets('newest first, filtered by currency, ten at a time',
        (t) async {
      await _pump(t);

      expect(find.text('Rate history'), findsOneWidget);
      expect(
          find.text('Newest first. A saved rate is never edited: every '
              'change is a new line.'),
          findsOneWidget);
      final filter = t.widget<SegmentedFilter>(find.byType(SegmentedFilter));
      expect([for (final o in filter.options) o.label],
          ['SAR', 'USD', 'AED', 'All']);
      expect(filter.selectedIndex, 0);

      // The newest save, above the one before it.
      final newest = t.getRect(find.text('Mon 7 Dec 2026 · 10:05'));
      final before = t.getRect(find.text('Mon 30 Nov 2026 · 09:55'));
      expect(newest.top, lessThan(before.top));
      expect(find.text('CEO · Weekly review'), findsNWidgets(10));
      expect(find.text('Market rate 74.80 › 74.92 (+0.12)'), findsOneWidget);
      expect(find.text('Agency ROE 76.50, no change'), findsOneWidget);
      expect(find.text('Gap Rs 1.58'), findsOneWidget);
      expect(find.text('Bank rate sheet of 7 Dec.'), findsOneWidget);
      expect(find.text('Market rate 73.80 › 74.80 (+1.00)'), findsOneWidget);
      expect(find.text('Agency ROE 75.50 › 76.50'), findsOneWidget);
      expect(find.text('Riyal up. ROE raised to keep the Rs 1.50 cushion.'),
          findsOneWidget);
      expect(find.text('Market rate 73.80, no change'), findsNWidgets(8));
      // The first save is the twelfth line: not shown yet.
      expect(find.text('Market rate 73.80 (first rate)'), findsNothing);

      expect(
          find.text('Showing 10 of 12 entries for the riyal. Kept for ever.'),
          findsOneWidget);
      await _tap(t, find.widgetWithText(TextButton, 'Show 10 more'));
      expect(
          find.text('Showing 12 of 12 entries for the riyal. Kept for ever.'),
          findsOneWidget);
      expect(find.text('Show 10 more'), findsNothing);
      expect(find.text('Market rate 73.80 (first rate)'), findsOneWidget);
      expect(find.text('Agency ROE 75.50 (first rate)'), findsOneWidget);
      expect(find.text('CEO · First rates'), findsOneWidget);

      await _tap(t, _filter('USD'));
      expect(
          find.text('Showing 1 of 1 entry for the dollar. Kept for ever.'),
          findsOneWidget);
      expect(find.text('Market rate 280.95 (first rate)'), findsOneWidget);
      expect(find.text('Agency ROE 286.50 (first rate)'), findsOneWidget);
      expect(find.text('Gap Rs 5.55'), findsOneWidget);
      expect(find.text('Bank rate sheet of 7 Dec.'), findsNothing);

      await _tap(t, _filter('AED'));
      expect(
          find.text('Showing 1 of 1 entry for the dirham. Kept for ever.'),
          findsOneWidget);

      await _tap(t, _filter('All'));
      expect(find.text('Showing 10 of 12 entries. Kept for ever.'),
          findsOneWidget);
      _nothingCut(t);
    });

    testWidgets('empty: the first rates start it', (t) async {
      await _pump(t,
          table: Stream.value(RateTable.empty),
          history: Stream.value(const <RateLogEntry>[]));
      expect(
          find.text('No changes yet. The first rates you save start the '
              'history.'),
          findsOneWidget);
      _nothingCut(t);
    });

    testWidgets('loading, and a failed read in plain words', (t) async {
      await _pump(t, history: _pending(), settle: false);
      expect(
          find.descendant(
              of: find.ancestor(
                  of: find.text('Rate history'),
                  matching: find.byType(AdminPanel)),
              matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);

      await _pump(t,
          history: Stream.error(FirebaseException(
              plugin: 'cloud_firestore',
              code: 'unavailable',
              message: 'raw history failure')));
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('The rate history could not be loaded: no connection.'),
          findsOneWidget);
      expect(find.textContaining('raw history failure'), findsNothing);
    });

    testWidgets('export: the columns, one row per currency, the name and '
        'never the login', (t) async {
      final calls = await _pump(t);
      await _tap(t, _button<OutlinedButton>('Export history'));

      final (name, headers, rows) = calls.exported!;
      expect(name, 'currency-rate-history');
      expect(headers, [
        'Date (Pakistan time)',
        'Currency',
        'Market rate before',
        'Market rate after',
        'Agency ROE before',
        'Agency ROE after',
        'Cushion',
        'By (name)',
        'Reason',
        'Note',
      ]);
      // Twelve saves: eleven riyal-only, the first with three currencies.
      expect(rows, hasLength(14));
      expect(rows.first, [
        'Mon 7 Dec 2026 · 10:05',
        'SAR',
        '74.80',
        '74.92',
        '76.50',
        '76.50',
        '1.50',
        'CEO',
        'Weekly review',
        'Bank rate sheet of 7 Dec.',
      ]);
      expect(rows.last, [
        'Mon 21 Sep 2026 · 10:00',
        'AED',
        '',
        '76.50',
        '',
        '78.00',
        '1.50',
        'CEO',
        'First rates',
        '',
      ]);
      for (final r in rows) {
        expect(r.any((cell) => cell.contains('@')), isFalse);
      }
    });

    testWidgets('a failed export says so in plain words', (t) async {
      await _pump(t,
          export: (_, _, _) async => throw StateError('raw export failure'));
      await _tap(t, _button<OutlinedButton>('Export history'));
      expect(find.text('The history could not be exported. Try again.'),
          findsOneWidget);
      expect(find.textContaining('raw export failure'), findsNothing);
    });
  });

  group('the 7-day state', () {
    testWidgets('a currency not reviewed for 7 days is amber, and the bell '
        'item is raised once the table is read', (t) async {
      final table = _live(reviewed: const {'USD': _mon30});
      final calls = await _pump(t, table: Stream.value(table));

      expect(find.text('REVIEW DUE'), findsOneWidget);
      expect(_pill(t, 'REVIEW DUE').color, cc.warning);
      expect(find.text('REVIEWED MON 7 DEC'), findsNWidgets(2));
      expect(_pill(t, 'REVIEWED MON 7 DEC').color, cc.success);
      expect(find.text('Market rate 280.95 · review due'), findsOneWidget);
      expect(find.text('Market rate 74.92'), findsOneWidget);
      expect(find.text('Due now'), findsOneWidget);
      expect(find.text('Last review Mon 30 Nov, 10:05'), findsOneWidget);

      // The screen hands the live table to the reminder after the read;
      // the reminder itself is in-app only (rate_table_test.dart).
      expect(calls.reminded, hasLength(1));
      expect(calls.reminded.single.$2, _now);
      final reminder =
          rateReminderFor(calls.reminded.single.$1, calls.reminded.single.$2);
      expect(reminder!.id, 'fxReview_20261207_USD');
      expect(reminder.data.containsKey('readBy'), isFalse);
      _nothingCut(t);
    });

    testWidgets('nothing due: no reminder to raise', (t) async {
      final calls = await _pump(t);
      expect(calls.reminded, hasLength(1));
      expect(
          rateReminderFor(calls.reminded.single.$1, calls.reminded.single.$2),
          isNull);
      expect(find.text('Due now'), findsNothing);
    });

    testWidgets('no table yet: no reminder', (t) async {
      final calls = await _pump(t, table: Stream.value(RateTable.empty));
      expect(calls.reminded, isEmpty);
    });
  });

  group('Change rates', () {
    testWidgets('prefilled with the rates in force, the suggestion as typed',
        (t) async {
      await _pump(t);
      await _openChange(t);

      for (final s in [
        'Currency',
        'SAR · Saudi riyal',
        'Market rate today (PKR for 1 SAR)',
        "From the bank's rate sheet.",
        'Your cushion (Rs)',
        'Suggested agency ROE',
        '74.92 + your cushion Rs 1.50 = 76.42, rounded up to the next Rs '
            '0.50.',
        'New agency ROE',
        'Reason',
        'Note (optional)',
        'From the minute you save, new quotations and new desk prices use '
            'this rate. Nothing already saved changes.',
      ]) {
        expect(find.descendant(of: _dialog, matching: find.text(s)),
            findsOneWidget,
            reason: s);
      }
      expect(find.text("From the bank's rate sheet. Accounts may also change "
          'this number.'), findsNothing);
      expect(_fieldText(t, _dialogField(0)), '74.92');
      expect(_fieldText(t, _dialogField(1)), '1.50');
      expect(_fieldText(t, _dialogField(2)), '76.50');
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
      expect(_button<FilledButton>('Save new rate'),
          findsOneWidget);

      // "Use suggested" fills the agency ROE with the suggestion.
      await _type(t, 2, '77.00');
      await _tap(t, find.widgetWithText(TextButton, 'Use suggested'));
      expect(_fieldText(t, _dialogField(2)), '76.50');

      // The suggestion follows what is typed.
      await _type(t, 0, '75');
      expect(
          find.text('75.00 + your cushion Rs 1.50 = 76.50, rounded up to the '
              'next Rs 0.50.'),
          findsOneWidget);
      await _type(t, 0, 'abc');
      expect(find.textContaining('+ your cushion'), findsNothing);
      _nothingCut(t);
    });

    testWidgets('every refusal of the save is said in the dialog',
        (t) async {
      final calls = await _pump(t);
      await _openChange(t);

      Future<void> refused(String sentence) async {
        await _saveDialog(t);
        expect(find.descendant(of: _dialog, matching: find.text(sentence)),
            findsOneWidget,
            reason: sentence);
      }

      await _type(t, 3, 'Weekly review');
      await _type(t, 0, 'abc');
      await refused('Type the SAR market rate as a number above 0, with up '
          'to 4 decimals, for example 74.92.');
      await _type(t, 0, '74.92351');
      await refused('Type the SAR market rate as a number above 0, with up '
          'to 4 decimals, for example 74.92.');
      await _type(t, 0, '74.92');
      await _type(t, 2, 'x');
      await refused('Type the SAR agency ROE as a number above 0, with up to '
          '4 decimals, for example 76.50.');
      await _type(t, 2, '76.50');
      await _type(t, 1, '-1');
      await refused('Type the SAR cushion in rupees, for example 1.50.');
      await _type(t, 1, '1.50');
      await _type(t, 0, '76.20');
      await _type(t, 2, '75.00');
      await refused('The SAR agency ROE (75.00) cannot be below the market '
          'rate (76.20).');
      await _type(t, 0, '74.92');
      await _type(t, 2, '76.50');
      await _type(t, 3, '');
      await refused('Type a reason, for example Weekly review.');

      // Each currency gives its own example figures (design 10.2).
      await t.tap(find.byType(DropdownButtonFormField<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('USD · US dollar').last);
      await t.pumpAndSettle();
      expect(find.text('Market rate today (PKR for 1 USD)'), findsOneWidget);
      expect(_fieldText(t, _dialogField(0)), '280.95');
      expect(_fieldText(t, _dialogField(1)), '5.50');
      expect(_fieldText(t, _dialogField(2)), '286.50');
      await _type(t, 3, 'Weekly review');
      await _type(t, 0, 'abc');
      await refused('Type the USD market rate as a number above 0, with up '
          'to 4 decimals, for example 280.95.');

      expect(calls.edits, isEmpty);
      _nothingCut(t);
    });

    testWidgets('a move of more than 5% is checked first; Save hands over '
        'the exact edit', (t) async {
      final calls = await _pump(t);
      await _openChange(t);
      await _type(t, 0, '79.55');
      await _type(t, 2, '81.50');
      await _type(t, 3, 'Weekly review');
      await _saveDialog(t);

      expect(find.text('Check the new rate'), findsOneWidget);
      expect(
          find.text('The SAR market rate moves by 6.2% (74.92 › 79.55). Is '
              'that right?'),
          findsOneWidget);
      expect(
          find.text('The SAR agency ROE moves by 6.5% (76.50 › 81.50). Is '
              'that right?'),
          findsOneWidget);
      await _tap(t, find.widgetWithText(TextButton, 'Go back'));
      expect(find.text('Check the new rate'), findsNothing);
      expect(calls.edits, isEmpty);
      expect(find.widgetWithText(AlertDialog, 'Change rates'), findsOneWidget);

      await _saveDialog(t);
      await _tap(t, find.widgetWithText(FilledButton, 'Yes, save it'));
      expect(calls.edits, [
        const RateEdit(
          lines: [
            RateEditLine(
                code: 'SAR', market: '79.55', agency: '81.50', cushion: '1.50'),
          ],
          reason: 'Weekly review',
          note: '',
          openedVersion: 12,
          first: false,
        ),
      ]);
      expect(_dialog, findsNothing);
      expect(
          find.text('New SAR rate saved. New quotations and desk prices use '
              'it from now.'),
          findsOneWidget);
    });

    testWidgets('an agency ROE that moves by more than 5% is checked too',
        (t) async {
      final calls = await _pump(t);
      await _openChange(t);
      await _type(t, 2, '765.00');
      await _type(t, 3, 'Weekly review');
      await _saveDialog(t);
      expect(
          find.text('The SAR agency ROE moves by 900.0% (76.50 › 765.00). Is '
              'that right?'),
          findsOneWidget);
      await _tap(t, find.widgetWithText(TextButton, 'Go back'));
      expect(calls.edits, isEmpty);
    });

    testWidgets('a save that changes nothing is a review; a new cushion '
        'alone is its own snack', (t) async {
      final calls = await _pump(t);
      await _openChange(t);
      await _type(t, 3, 'Weekly review');
      await _type(t, 4, 'Bank rate sheet of 8 Dec.');
      await _saveDialog(t);
      expect(calls.edits.single.note, 'Bank rate sheet of 8 Dec.');
      expect(find.text('SAR rates reviewed. Nothing changed.'),
          findsOneWidget);

      await _openChange(t);
      await _type(t, 1, '2.00');
      await _type(t, 3, 'Cushion');
      await _saveDialog(t);
      expect(calls.edits.last.lines.single.cushion, '2.00');
      expect(
          find.text('SAR cushion saved. The suggested agency ROE uses it from '
              'now; the agency ROE itself has not changed.'),
          findsOneWidget);
    });

    testWidgets('refused by the rules, or failed: nothing saved, in words',
        (t) async {
      const denied = 'Nothing was saved. Only the owner accounts can change '
          'rates until the new database rules are published.';
      var fail = false;
      await _pump(t,
          save: (edit) async => throw (fail
              ? StateError('raw failure 42')
              : const RateSaveRefused(denied)));
      await _openChange(t);
      await _type(t, 3, 'Weekly review');
      await _saveDialog(t);
      expect(find.descendant(of: _dialog, matching: find.text(denied)),
          findsOneWidget);

      fail = true;
      await _saveDialog(t);
      expect(
          find.descendant(
              of: _dialog,
              matching: find.text(
                  'Nothing was saved. Check your connection and try again.')),
          findsOneWidget);
      expect(find.textContaining('raw failure 42'), findsNothing);
      expect(find.text(denied), findsNothing);
      _nothingCut(t);

      await _tap(t, find.widgetWithText(TextButton, 'Cancel'));
      expect(_dialog, findsNothing);
    });

    testWidgets('a form opened before someone else saved is refused',
        (t) async {
      const stale = 'Someone saved the rates while you were typing. Nothing '
          'was saved. Close this and open Change rates again to see the new '
          'numbers.';
      await _pump(t, save: (edit) async => throw const RateSaveRefused(stale));
      await _openChange(t);
      await _type(t, 3, 'Weekly review');
      await _saveDialog(t);
      expect(find.text(stale), findsOneWidget);
    });
  });

  group('the first rates', () {
    testWidgets('an owner login types all three; the old table for '
        'reference; the first-save refusal', (t) async {
      final calls = await _pump(t,
          table: Stream.value(RateTable.empty),
          legacy: Stream.value(
              const FxRates({'SAR': 74.0, 'USD': 278.0, 'GBP': 350.0})));

      // The band before the first rates.
      Finder pane(String label) =>
          find.ancestor(of: find.text(label), matching: find.byType(HeroStat));
      expect(find.descendant(of: pane('SAR · AGENCY ROE'),
          matching: find.text('Not set yet')), findsOneWidget);
      expect(find.text('Not set yet'), findsNWidgets(3));
      expect(find.text('—'), findsNWidgets(4));
      expect(find.text('After the first rates'), findsOneWidget);
      expect(find.text('Change rates'), findsNothing);
      expect(find.text('Export history'), findsNothing);

      expect(find.text('Type the first rates'), findsOneWidget);
      expect(
          find.text('No rates yet. Until you save the first rates, new '
              'quotations start at ROE 77 and the procurement desk keeps its '
              'old rate table. Type all three currencies; nothing is copied '
              'from the old tables.'),
          findsOneWidget);
      expect(find.text('Rates in force'), findsNothing);
      for (final c in ['SAR', 'USD', 'AED']) {
        expect(find.text('Market rate (PKR for 1 $c)'), findsOneWidget);
      }
      expect(find.text('Cushion (Rs)'), findsNWidgets(3));
      expect(find.text('Agency ROE'), findsNWidgets(3));
      expect(find.text('Suggested agency ROE —'), findsNWidgets(3));

      // The text fields, in order: SAR market, cushion, agency; USD …;
      // AED …; the reason.
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(10));
      expect(_fieldText(t, fields.at(1)), '1.50');
      expect(_fieldText(t, fields.at(4)), '5.50');
      expect(_fieldText(t, fields.at(7)), '1.50');

      expect(
          find.text("The desk's old table, for reference only: SAR 74 · USD "
              '278 · AED 76 (built-in). It is kept as it is, read only.'),
          findsOneWidget);
      expect(
          find.text('The old table also has GBP. After you save, a new GBP '
              'quote has no rate and cannot be approved.'),
          findsOneWidget);

      // The suggestion as typed, and "Use suggested".
      await t.enterText(fields.at(0), '74.92');
      await t.pump();
      expect(find.text('Suggested agency ROE 76.50'), findsOneWidget);
      await _tap(t, find.widgetWithText(TextButton, 'Use suggested').first);
      expect(_fieldText(t, fields.at(2)), '76.50');

      // A currency left out: nothing is saved.
      await t.enterText(fields.at(3), '280.95');
      await t.enterText(fields.at(5), '286.50');
      await t.enterText(fields.at(9), 'First rates');
      await _tap(t, _button<FilledButton>('Save the first rates'));
      expect(
          find.text('Type both numbers for SAR, USD and AED. The first save '
              'sets all three.'),
          findsOneWidget);
      expect(calls.edits, isEmpty);
      _nothingCut(t);
    });

    testWidgets('a market rate more than 5% from the old table is checked; '
        'Save hands over the exact edit', (t) async {
      final calls = await _pump(t,
          table: Stream.value(RateTable.empty),
          legacy: Stream.value(const FxRates({'SAR': 74.0, 'USD': 278.0})),
          save: (edit) async => _entryFor(RateTable.empty, edit));
      final fields = find.byType(TextField);
      for (final (i, text) in [
        (0, '79.55'),
        (2, '81.50'),
        (3, '280.95'),
        (5, '286.50'),
        (6, '76.50'),
        (8, '78.00'),
        (9, 'First rates'),
      ]) {
        await t.enterText(fields.at(i), text);
      }
      await t.pump();
      await _tap(t, _button<FilledButton>('Save the first rates'));
      expect(find.text('Check the new rate'), findsOneWidget);
      expect(
          find.text("The SAR market rate (79.55) is 7.5% away from the desk's "
              'old table (74.00). Is that right?'),
          findsOneWidget);
      // USD 280.95 is 1.1% from 278 and AED 76.50 0.7% from the built-in
      // 76: not asked about.
      expect(find.textContaining('The USD market rate'), findsNothing);
      expect(find.textContaining('The AED market rate'), findsNothing);
      await _tap(t, find.widgetWithText(FilledButton, 'Yes, save it'));

      expect(calls.edits, [
        const RateEdit(
          lines: [
            RateEditLine(
                code: 'SAR', market: '79.55', agency: '81.50', cushion: '1.50'),
            RateEditLine(
                code: 'USD',
                market: '280.95',
                agency: '286.50',
                cushion: '5.50'),
            RateEditLine(
                code: 'AED', market: '76.50', agency: '78.00', cushion: '1.50'),
          ],
          reason: 'First rates',
          openedVersion: 0,
          first: true,
        ),
      ]);
      expect(
          find.text('First rates saved. New quotations now start at the '
              'agency ROE and the desk uses these rates.'),
          findsOneWidget);
    });

    testWidgets('a Super Admin record that is not an owner login: no form',
        (t) async {
      await _pump(t, me: _superStaff, table: Stream.value(RateTable.empty));
      expect(find.text('No rates yet. The owner accounts type the first '
          'rates here.'), findsOneWidget);
      expect(find.text('Type the first rates'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Only the owner accounts can change rates until the '
          'new database rules are published.'), findsOneWidget);
      _nothingCut(t);
    });
  });

  group('a Super Admin record that is not an owner login', () {
    testWidgets('reads everything, changes nothing', (t) async {
      await _pump(t, me: _superStaff);
      expect(find.text('Only the owner accounts can change rates until the '
          'new database rules are published.'), findsOneWidget);
      expect(find.text('Change rates'), findsNothing);
      expect(_button<OutlinedButton>('Export history'),
          findsOneWidget);
      expect(find.text('REVIEWED MON 7 DEC'), findsNWidgets(3));
      expect(find.byType(TextField), findsNothing);
      _nothingCut(t);
    });
  });

  group('reading the table', () {
    testWidgets('loading', (t) async {
      await _pump(t, table: _pending(), settle: false);
      expect(find.text('Loading rates…'), findsOneWidget);
      expect(find.byType(ConsoleHero), findsNothing);
      expect(_button<TextButton>('Settings'), findsOneWidget);
    });

    for (final (error, reason) in [
      (
        FirebaseException(
            plugin: 'cloud_firestore', code: 'unavailable', message: 'raw A'),
        'no connection'
      ),
      (
        FirebaseException(
            plugin: 'cloud_firestore',
            code: 'deadline-exceeded',
            message: 'raw A'),
        'no connection'
      ),
      (
        FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: 'raw A'),
        'your account cannot read them'
      ),
      (StateError('raw A'), 'an unexpected error'),
    ]) {
      testWidgets('a failed read: $reason', (t) async {
        await _pump(t, table: Stream.error(error));
        await t.pump(const Duration(milliseconds: 50));
        expect(
            find.text('The rates could not be loaded: $reason. Check the '
                'connection and open this page again.'),
            findsOneWidget);
        expect(find.textContaining('raw A'), findsNothing);
        expect(find.byType(ConsoleHero), findsNothing);
      });
    }

    testWidgets('a failed read stays in plain words while it is tried again, '
        'and the page comes once a try answers', (t) async {
      _window(t, _computer);
      var reads = 0;
      // Riverpod's own retry, as in the console: no retry override here.
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(_owner)),
          rateTableProvider.overrideWith((ref) => ++reads == 1
              ? Stream<RateTable>.error(FirebaseException(
                  plugin: 'cloud_firestore', code: 'unavailable'))
              : Stream.value(_live())),
          rateHistoryProvider
              .overrideWith((ref) => Stream.value(_history)),
          legacyDeskRatesProvider
              .overrideWith((ref) => Stream.value(FxRates.empty)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CurrencyRatesScreen(
                onBack: () {}, remind: (_, _) async {}, clock: () => _now),
          ),
        ),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(
          find.text('The rates could not be loaded: no connection. Check the '
              'connection and open this page again.'),
          findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('Rates in force'), findsOneWidget);
      expect(find.textContaining('could not be loaded'), findsNothing);
    });

    test('the three plain causes', () {
      expect(rateReadReason(TimeoutException('raw')), 'no connection');
      expect(rateReadReason(Exception('network request failed')),
          'no connection');
      expect(
          rateReadReason(FirebaseException(
              plugin: 'cloud_firestore', code: 'internal')),
          'an unexpected error');
    });
  });

  group('phone and computer, light and dark', () {
    for (final width in [_phone, _computer]) {
      for (final dark in [false, true]) {
        final where = '${width.toInt()} px, ${dark ? 'dark' : 'light'}';

        testWidgets('a live table with a currency due, $where', (t) async {
          if (dark) _dark();
          await _pump(t,
              width: width,
              table: Stream.value(_live(reviewed: const {'AED': _mon30})));
          expect(find.text('Market rate 76.50 · review due'), findsOneWidget);
          if (width < 1060) {
            // A card per currency instead of the table.
            expect(find.text('Market rate · for costs'), findsNothing);
            expect(find.text('Market rate · costs'), findsNWidgets(3));
            expect(find.text('Agency ROE · prices'), findsNWidgets(3));
            expect(find.text('REVIEWED 7 DEC'), findsNWidgets(2));
            expect(find.text('REVIEW DUE'), findsOneWidget);
            expect(
                find.text('Gap Rs 1.58 (2.1%). Market rate since Mon 7 Dec, '
                    'ROE since Mon 30 Nov.'),
                findsOneWidget);
            expect(
                find.text('Gap Rs 5.55 (2.0%). Market rate since Mon 7 Dec, '
                    'ROE since Mon 7 Dec.'),
                findsOneWidget);
            expect(find.text('Always 1. The books are kept in rupees.'),
                findsOneWidget);
            // One pane to a row: "· review due" is never cut.
            final sar = t.getRect(find.ancestor(
                of: find.text('SAR · AGENCY ROE'),
                matching: find.byType(HeroStat)));
            final usd = t.getRect(find.ancestor(
                of: find.text('USD · AGENCY ROE'),
                matching: find.byType(HeroStat)));
            expect(usd.left, sar.left);
            expect(usd.top, greaterThan(sar.bottom));
            // One column: who may change rates under the history.
            expect(
                t.getRect(find.text('Who may change rates')).top,
                greaterThan(t.getRect(find.text('Rate history')).bottom));
          } else {
            expect(find.text('Market rate · for costs'), findsOneWidget);
            expect(find.text('Market rate · costs'), findsNothing);
          }
          final title = t.widget<Text>(find.text('Rates in force'));
          expect(title.style!.color,
              dark ? ConsoleDark.textPrimary : AppColors.textPrimary);
          _nothingCut(t);

          await _openChange(t);
          _nothingCut(t);
          await _tap(t, find.widgetWithText(TextButton, 'Cancel'));
          await _tap(t, _filter('All'));
          _nothingCut(t);
        });

        testWidgets('the first rates, $where', (t) async {
          if (dark) _dark();
          await _pump(t,
              width: width,
              table: Stream.value(RateTable.empty),
              legacy: Stream.value(const FxRates({'SAR': 74.0})));
          expect(find.text('Type the first rates'), findsOneWidget);
          _nothingCut(t);
        });

        testWidgets('read only, $where', (t) async {
          if (dark) _dark();
          await _pump(t, width: width, me: _superStaff);
          expect(find.textContaining('Only the owner accounts'),
              findsOneWidget);
          _nothingCut(t);
        });
      }
    }
  });

  group('Settings', () {
    Future<int Function()> card(WidgetTester t, Stream<RateTable> table,
        {double width = _computer}) async {
      _window(t, width, 900);
      var opened = 0;
      await t.pumpWidget(_app(
        SingleChildScrollView(
          child: CurrencyRatesSettingsCard(
              onOpen: () => opened++, clock: () => _now),
        ),
        table: table,
      ));
      await _settle(t);
      return () => opened;
    }

    testWidgets('the first card: the agency ROEs in force, and Open',
        (t) async {
      final opened = await card(t, Stream.value(_live()));
      expect(find.text('Currencies and rates'), findsOneWidget);
      expect(
          find.text('One rate table for the whole system: the market rate and '
              'the agency ROE for SAR, USD and AED, with every change kept.'),
          findsOneWidget);
      expect(find.text('Agency ROE in force: SAR 76.50 · USD 286.50 · AED 78.00'),
          findsOneWidget);
      expect(find.textContaining('Review due', findRichText: true),
          findsNothing);
      await _tap(t, _button<FilledButton>('Open'));
      expect(opened(), 1);
      _nothingCut(t);
    });

    testWidgets('the first card: review due in the warning colour',
        (t) async {
      await card(t, Stream.value(_live(reviewed: const {'SAR': _mon30})));
      expect(
          find.text('Agency ROE in force: SAR 76.50 · USD 286.50 · AED 78.00 · '
              'Review due'),
          findsOneWidget);
      final line = t.widget<Text>(find.text('Agency ROE in force: SAR 76.50 · '
          'USD 286.50 · AED 78.00 · Review due'));
      final due = (line.textSpan! as TextSpan).children!.last as TextSpan;
      expect(due.text, ' · Review due');
      expect(due.style!.color, cc.warning);
    });

    testWidgets('the first card before the first rates, and on a phone',
        (t) async {
      await card(t, Stream.value(RateTable.empty), width: 390);
      expect(
          find.text('No rates yet. New quotations start at ROE 77 and the desk '
              'uses its old table until the first rates are saved.'),
          findsOneWidget);
      _nothingCut(t);
    });

    testWidgets('the first card while loading, and on a failed read',
        (t) async {
      await card(t, _pending());
      expect(find.text('Loading rates…'), findsOneWidget);
      await card(
          t,
          Stream.error(FirebaseException(
              plugin: 'cloud_firestore', code: 'permission-denied')));
      await t.pump(const Duration(milliseconds: 50));
      expect(
          find.text('The rates could not be loaded: your account cannot read '
              'them. Check the connection and open this page again.'),
          findsOneWidget);
    });

    // The whole Settings section, as the console shows it.
    //
    // Two of its existing cards cannot be pumped cleanly in a test, and
    // neither is touched by this step: the tracking card reads Firestore
    // in initState with no Firebase app (a FirebaseException, `no-app`),
    // and the notifications card puts SwitchListTiles on a coloured panel
    // (a debug-only "ListTile background color or ink splashes may be
    // invisible" report). Exactly those two reports are set aside here,
    // by their own words; anything else fails the test as usual.
    testWidgets('the section: seven chips, Open and back, the website card, '
        'and the link that scrolls to it', (t) async {
      _window(t, _computer, 1100);
      final original = FlutterError.onError;
      FlutterError.onError = (details) {
        final e = details.exception;
        final known = (e is FirebaseException && e.code == 'no-app') ||
            (e is FlutterError &&
                e.message.startsWith('ListTile background color or ink '
                    'splashes may be invisible.'));
        if (!known) original?.call(details);
      };
      try {
        await t.pumpWidget(_app(const AdminSettingsSection(), me: _owner));
        await _settle(t);

        SegmentedFilter chips() =>
            t.widget<SegmentedFilter>(find.byType(SegmentedFilter));
        expect([for (final o in chips().options) o.label], [
          'Currencies and rates',
          'Brand Logo',
          'Payment',
          'Website rates',
          'Notifications',
          'Tracking',
          'Coming next',
        ]);
        expect(
            find.text('Currencies and rates, brand logo, payment details, '
                'website display rates, notifications and tracking. Website '
                'settings go live on the site as soon as they are saved.'),
            findsOneWidget);
        // The new card comes first.
        expect(
            t.getRect(find.byType(CurrencyRatesSettingsCard)).top,
            lessThan(t.getRect(find.text('Brand Logo').last).top));
        // The website card's new title and words.
        expect(find.text('Website display rates'), findsOneWidget);
        expect(find.text('Currency Rates'), findsNothing);
        expect(
            find.text('PKR per 1 unit — used only for the "≈" display prices '
                'when visitors switch currency. Prices remain PKR for '
                'booking. Not used for quotations, supplier quotes or the '
                'books: those use Settings › Currencies and rates. Leave a '
                'rate blank to keep the saved rate.'),
            findsOneWidget);
        expect(
            find.textContaining('Website display rates and PayFast card '
                'payments'),
            findsOneWidget);

        // Open: the rates page in place of the body.
        await _tap(t, _button<FilledButton>('Open'));
        expect(find.byType(CurrencyRatesScreen), findsOneWidget);
        expect(find.byType(SectionToolbar), findsNothing);
        expect(find.text('Rates in force'), findsOneWidget);

        // Back: Settings again.
        await _tap(t, _button<TextButton>('Settings'));
        expect(find.byType(CurrencyRatesScreen), findsNothing);
        expect(find.byType(SectionToolbar), findsOneWidget);

        // "Open Website display rates": Settings, scrolled to that card.
        await _tap(t, _button<FilledButton>('Open'));
        await _tap(
            t, find.widgetWithText(TextButton, 'Open Website display rates'));
        expect(find.byType(CurrencyRatesScreen), findsNothing);
        expect(chips().selectedIndex, 3);
        final scroll = t.state<ScrollableState>(find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down));
        expect(scroll.position.pixels, greaterThan(0));
        final viewport = t.getRect(find.byWidget(scroll.widget));
        final title = t.getRect(find.text('Website display rates'));
        expect(title.top, greaterThanOrEqualTo(viewport.top));
        expect(title.top, lessThan(viewport.top + 80));
        expect(t.takeException(), isNull);
      } finally {
        FlutterError.onError = original;
      }
    });
  });
}
