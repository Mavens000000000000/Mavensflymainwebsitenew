/// Settings › Currencies and rates (multi-currency step 1, design 4.2).
///
/// One table for the whole system: for SAR, USD and AED a market rate
/// (what one unit costs us, for supplier costs) and an agency ROE (what
/// we charge customers, for prices), each with since when it holds, and
/// the history of every save. Laid out from the approved picture
/// (multicurrency/proto/rates.html): the navy band with the three agency
/// ROEs and the next weekly review; under it, on a wide screen, the rates
/// and their history on the left and who may change them on the right;
/// on a narrow one, one column with a card per currency.
///
/// ── WHO MAY CHANGE A RATE ─────────────────────────────────────────────
///
/// Under today's database rules only the owner logins can write the
/// table, so only an owner login ([canEnterWorkspace] with the CEO door,
/// the same question the rules ask) is offered "Change rates" and the
/// first-rates form. A Super Admin staff record that is not an owner
/// login reads everything and is told why it cannot change anything.
///
/// ── THE 7-DAY STATE (decision 2) ──────────────────────────────────────
///
/// A currency not reviewed for 7 days is "review due" ([isRateStale]):
/// its status chip turns amber, its band tile says so, and the screen
/// raises the weekly in-app bell item ([remindIfRatesStale]) after every
/// successful read of a live table. In-app only: never WhatsApp, push or
/// e-mail. It never blocks anything.
///
/// Every decision about a save is made by the pure functions of
/// `data/models/rate_table.dart`; the transaction is
/// `data/rate_table_repo.dart`'s. This file shows and asks.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart' show exportSheet;
import '../../data/models/cms_models.dart' show StaffMember;
import '../../data/models/fx.dart' show FxRates;
import '../../data/models/rate_table.dart';
import '../../data/rate_table_repo.dart';
import 'admin_providers.dart' show adminRepoProvider, staffSelfProvider;
import 'portal/department_portal.dart' show Workspace, canEnterWorkspace;
import 'widgets/admin_ui.dart' show AdminPanel;
import 'widgets/console_components.dart'
    show SegmentedFilter, SegmentedOption, StatusChip;
import 'widgets/console_hero.dart';

/// Writes one owner's edit and returns the history entry it wrote, or
/// throws ([RateSaveRefused] carries the sentence to show).
typedef RateSaver = Future<RateLogEntry> Function(RateEdit edit);

/// Builds and hands over the history spreadsheet.
typedef RateHistoryExporter = Future<void> Function(
    String filename, List<String> headers, List<List<String>> rows);

/// Raises the weekly bell item for a live table read at [now].
typedef RateReminder = Future<void> Function(RateTable table, DateTime now);

/// The plain cause of a failed read, the `<reason>` of "… could not be
/// loaded: `<reason>`." Never the error's own text, which means nothing
/// to the person reading it (design 4.2).
String rateReadReason(Object error) {
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' => 'your account cannot read them',
      'unavailable' || 'deadline-exceeded' => 'no connection',
      _ => 'an unexpected error',
    };
  }
  if (error is TimeoutException ||
      '$error'.toLowerCase().contains('network')) {
    return 'no connection';
  }
  return 'an unexpected error';
}

/// From this content width the page is two columns and the rates are a
/// table; under it, one column with a card per currency (design 4.2).
const _wideFrom = 1060.0;

/// History lines shown at first, and added by "Show 10 more".
const _historyPage = 10;

const _names = {'SAR': 'Saudi riyal', 'USD': 'US dollar', 'AED': 'UAE dirham'};

/// "for the riyal" in the history footer.
const _theCurrency = {
  'SAR': 'the riyal',
  'USD': 'the dollar',
  'AED': 'the dirham',
};

/// What the procurement desk's old table falls back to for a currency it
/// does not hold: the server's built-in numbers (`DEFAULT_RATES` in
/// functions/vendor-pull.js). Shown on the first-rates card for
/// reference, marked "(built-in)"; never used to convert anything here.
const _oldDeskBuiltIn = {'SAR': 74.0, 'USD': 278.0, 'AED': 76.0};

const _sentenceSaveFailed =
    'Nothing was saved. Check your connection and try again.';
const _sentenceFirstSaved = 'First rates saved. New quotations now start at '
    'the agency ROE and the desk uses these rates.';
const _sentenceExportFailed = 'The history could not be exported. Try again.';

/// The export's columns (design 4.2). "By (name)" holds the saver's
/// name, never the login address.
const kRateHistoryExportHeaders = [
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
];

/// The export's rows: one per currency in each save, newest save first,
/// as the screen lists them.
List<List<String>> rateHistoryExportRows(List<RateLogEntry> entries) => [
      for (final e in entries.reversed)
        for (final c in e.changes)
          [
            _when(e.at),
            c.code,
            c.marketFrom == null ? '' : formatRate(c.marketFrom!),
            formatRate(c.marketTo),
            c.agencyFrom == null ? '' : formatRate(c.agencyFrom!),
            formatRate(c.agencyTo),
            formatCushion(c.cushion),
            e.byName,
            e.reason,
            e.note,
          ],
    ];

/// The snack after a save: what the save did, in the owner's words
/// (design 4.2; a save that changed only cushions, design 10.2).
String rateSavedMessage(RateLogEntry entry) {
  if (entry.kind == 'first') return _sentenceFirstSaved;
  final cushions = entry.cushionOnlyCodes;
  if (cushions.isNotEmpty) {
    return [
      for (final c in cushions)
        '$c cushion saved. The suggested agency ROE uses it from now; '
            'the agency ROE itself has not changed.',
    ].join(' ');
  }
  final codes = [
    for (final c in kRateCurrencies)
      if (entry.changes.any((x) => x.code == c)) c,
  ];
  return [
    for (final c in codes)
      entry.kind == 'review'
          ? '$c rates reviewed. Nothing changed.'
          : 'New $c rate saved. New quotations and desk prices use it '
              'from now.',
  ].join(' ');
}

/// "Mon 7 Dec 2026 · 10:05", Pakistan time; the stored text when it is
/// not a date.
String _when(String iso) {
  final t = RateStamp(at: iso).when;
  return t == null ? iso : pkDayTime(t);
}

/// [raw] as a cushion in ten-thousandths: 0 or more, at most 2
/// decimals, commas and spaces ignored. The same reading as the save's
/// (refusal 6 of `applyRateEdit`); used here only for the live
/// suggestion.
int? _cushionUnits(String raw) {
  final s = raw.replaceAll(RegExp(r'[,\s]'), '');
  final m = RegExp(r'^(\d*)(?:\.(\d{0,2}))?$').firstMatch(s);
  if (m == null) return null;
  final whole = m.group(1) ?? '';
  final frac = m.group(2) ?? '';
  if (whole.isEmpty && frac.isEmpty) return null;
  final digits = whole.replaceFirst(RegExp(r'^0+'), '');
  if (digits.length > 11) return null;
  final w = digits.isEmpty ? 0 : int.parse(digits);
  final f = frac.isEmpty ? 0 : int.parse(frac.padRight(4, '0'));
  return w * kRateUnit + f;
}

/// The suggested agency ROE for what is typed, and the sentence that
/// shows the arithmetic; null when either number cannot be read.
({String roe, String sentence})? _suggestion(String market, String cushion) {
  final m = parseRateUnits(market);
  final c = _cushionUnits(cushion);
  if (m == null || c == null) return null;
  final roe = suggestedRoe(unitsToRate(m), unitsToRate(c));
  return (
    roe: formatRate(roe),
    sentence: '${formatRate(unitsToRate(m))} + your cushion Rs '
        '${formatCushion(unitsToRate(c))} = ${formatRate(unitsToRate(m + c))}, '
        'rounded up to the next Rs 0.50.',
  );
}

/// More than 5% between [fromUnits] and [toUnits], as "6.2%"; null when
/// the move is 5% or less.
String? _bigMove(int fromUnits, int toUnits) {
  if (fromUnits <= 0) return null;
  final delta = (toUnits - fromUnits).abs();
  if (delta * 20 <= fromUnits) return null;
  return '${((delta * 1000 / fromUnits).round() / 10).toStringAsFixed(1)}%';
}

bool _isOwner(StaffMember? me) =>
    me != null && canEnterWorkspace(me, Workspace.ceo);

/// Settings › Currencies and rates. Shown in place of the Settings body;
/// [onBack] returns to Settings and [onOpenWebsiteRates] to its website
/// display rates card.
class CurrencyRatesScreen extends ConsumerStatefulWidget {
  const CurrencyRatesScreen({
    super.key,
    required this.onBack,
    this.onOpenWebsiteRates,
    this.saveEdit,
    this.exportHistory,
    this.remind,
    this.clock,
  });

  final VoidCallback onBack;
  final VoidCallback? onOpenWebsiteRates;

  /// The owner's save. Defaults to [saveRateEdit].
  final RateSaver? saveEdit;

  /// The history spreadsheet. Defaults to [exportSheet].
  final RateHistoryExporter? exportHistory;

  /// The weekly bell item. Defaults to [remindIfRatesStale].
  final RateReminder? remind;

  /// Now. Defaults to the device clock.
  final DateTime Function()? clock;

  @override
  ConsumerState<CurrencyRatesScreen> createState() =>
      _CurrencyRatesScreenState();
}

class _CurrencyRatesScreenState extends ConsumerState<CurrencyRatesScreen> {
  /// SAR, USD, AED, All.
  int _filter = 0;
  int _shown = _historyPage;
  bool _exporting = false;

  /// Keeps what the owner typed into the first rates when a resize moves
  /// the card between the one- and two-column layouts.
  final _firstRatesKey = GlobalKey();

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    // After every successful read of a live table: the weekly bell item
    // when a currency is review due. remindIfRatesStale writes each
    // week's item once per browser session and never throws.
    ref.listenManual<AsyncValue<RateTable>>(rateTableProvider, (_, next) {
      if (next case AsyncData(:final value) when value.isLive) {
        final remind = widget.remind ??
            (RateTable t, DateTime now) => remindIfRatesStale(t, now: now);
        unawaited(remind(value, _now()));
      }
    }, fireImmediately: true);
  }

  RateSaver _saver(StaffMember me) =>
      widget.saveEdit ??
      (edit) => saveRateEdit(edit, me: me, audit: ref.read(adminRepoProvider));

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        backgroundColor: error ? cc.error : null,
        content: Text(message),
      ));
  }

  Future<void> _openChange(RateTable table, StaffMember me) async {
    final entry = await showDialog<RateLogEntry>(
      context: context,
      // A half-typed rate is not thrown away by a stray tap outside.
      barrierDismissible: false,
      builder: (context) => _ChangeRatesDialog(
          table: table, me: me, save: _saver(me), now: _now),
    );
    if (entry != null) _snack(rateSavedMessage(entry));
  }

  Future<void> _export() async {
    final history = ref.read(rateHistoryProvider);
    if (history.hasError || !history.hasValue) {
      _snack(_sentenceExportFailed, error: true);
      return;
    }
    setState(() => _exporting = true);
    try {
      await (widget.exportHistory ?? exportSheet)('currency-rate-history',
          kRateHistoryExportHeaders, rateHistoryExportRows(history.requireValue));
    } catch (_) {
      _snack(_sentenceExportFailed, error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Every provider is watched here, in build, and handed down: the
    // LayoutBuilder below runs at layout time, after the build that
    // keeps a watch alive.
    final table = ref.watch(rateTableProvider);
    final history = ref.watch(rateHistoryProvider);
    final me = ref.watch(staffSelfProvider).value;
    final owner = _isOwner(me);
    // The desk's old table is read only for the first-rates card.
    final legacy = owner &&
            table.hasValue &&
            !table.hasError &&
            !table.requireValue.isLive
        ? ref.watch(legacyDeskRatesProvider)
        : null;
    final now = _now();
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= _wideFrom;
      final List<Widget> body;
      if (table.hasError) {
        body = [
          _Notice(
            icon: Icons.cloud_off_outlined,
            text: 'The rates could not be loaded: '
                '${rateReadReason(table.error!)}. Check the connection and '
                'open this page again.',
          ),
        ];
      } else if (table.hasValue) {
        body = _page(table.requireValue,
            history: history,
            legacy: legacy,
            me: me,
            now: now,
            wide: wide);
      } else {
        body = const [_Loading(text: 'Loading rates…')];
      }
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Settings'),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            ...body,
          ],
        ),
      );
    });
  }

  List<Widget> _page(RateTable table,
      {required AsyncValue<List<RateLogEntry>> history,
      required AsyncValue<FxRates>? legacy,
      required StaffMember? me,
      required DateTime now,
      required bool wide}) {
    final owner = _isOwner(me);
    final live = table.isLive;
    final Widget rates;
    if (live) {
      rates = _RatesInForce(table: table, now: now, wide: wide);
    } else if (owner) {
      rates = _FirstRatesCard(
        key: _firstRatesKey,
        table: table,
        legacy: legacy ?? const AsyncLoading<FxRates>(),
        me: me!,
        save: _saver(me),
        now: _now,
        onSaved: (entry) => _snack(rateSavedMessage(entry)),
      );
    } else {
      rates = const _Panel(
        title: 'Rates in force',
        subtitle:
            'PKR for one unit. A new rate applies from the minute it is saved.',
        children: [
          Text('No rates yet. The owner accounts type the first rates here.'),
        ],
      );
    }
    final left = <Widget>[
      _UsesCard(wide: wide),
      rates,
      _history(history),
    ];
    final right = <Widget>[
      const _WhoMayCard(),
      _WebsiteCard(onOpen: widget.onOpenWebsiteRates),
    ];
    return [
      _Band(
        table: table,
        now: now,
        onChange: owner && live ? () => _openChange(table, me!) : null,
        onExport: live ? (_exporting ? null : _export) : null,
        showExport: live,
      ),
      if (!owner) ...[
        const SizedBox(height: AppSpace.md),
        const _Notice(
          icon: Icons.lock_outline,
          text: 'Only the owner accounts can change rates until the new '
              'database rules are published.',
        ),
      ],
      const SizedBox(height: AppSpace.md),
      if (wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 2, child: _stack(left)),
            const SizedBox(width: AppSpace.md),
            Expanded(child: _stack(right)),
          ],
        )
      else
        _stack([...left, ...right]),
    ];
  }

  Widget _stack(List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.md),
            children[i],
          ],
        ],
      );

  Widget _history(AsyncValue<List<RateLogEntry>> history) {
    const filters = ['SAR', 'USD', 'AED', 'All'];
    final code = _filter < kRateCurrencies.length ? filters[_filter] : null;
    final Widget content;
    if (history.hasError) {
      content = Text(
          'The rate history could not be loaded: '
          '${rateReadReason(history.error!)}.',
          style: AppType.bodySmall(color: cc.error));
    } else if (!history.hasValue) {
      content = const _Loading();
    } else {
      final newestFirst = [
        for (final e in history.requireValue.reversed)
          if (code == null || e.changes.any((c) => c.code == code)) e,
      ];
      if (newestFirst.isEmpty) {
        content = Text(
            'No changes yet. The first rates you save start the history.',
            style: AppType.bodySmall(color: cc.textTertiary));
      } else {
        final shown = math.min(_shown, newestFirst.length);
        final total = newestFirst.length;
        final noun = total == 1 ? 'entry' : 'entries';
        final whose = code == null ? '' : ' for ${_theCurrency[code]}';
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in newestFirst.take(shown))
              _HistoryLine(entry: e, code: code),
            Container(
              padding: const EdgeInsets.only(top: AppSpace.smd),
              decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: cc.line))),
              child: Wrap(
                spacing: AppSpace.smd,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Showing $shown of $total $noun$whose. Kept for ever.',
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 12.5)),
                  if (shown < total)
                    TextButton(
                      onPressed: () =>
                          setState(() => _shown += _historyPage),
                      child: const Text('Show 10 more'),
                    ),
                ],
              ),
            ),
          ],
        );
      }
    }
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, c) {
            const title = _Title(
              title: 'Rate history',
              subtitle: 'Newest first. A saved rate is never edited: every '
                  'change is a new line.',
              icon: Icons.history,
            );
            final filter = SegmentedFilter(
              options: [for (final f in filters) SegmentedOption(f)],
              selectedIndex: _filter,
              onChanged: (i) => setState(() {
                _filter = i;
                _shown = _historyPage;
              }),
            );
            if (c.maxWidth >= 600) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: title),
                  const SizedBox(width: AppSpace.md),
                  filter,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                const SizedBox(height: AppSpace.smd),
                filter,
              ],
            );
          }),
          const SizedBox(height: AppSpace.smd),
          content,
        ],
      ),
    );
  }
}

// ── The band ───────────────────────────────────────────────────────────

class _Band extends StatelessWidget {
  const _Band({
    required this.table,
    required this.now,
    required this.onChange,
    required this.onExport,
    required this.showExport,
  });

  final RateTable table;
  final DateTime now;

  /// Null hides "Change rates" (not an owner login, or no rates yet).
  final VoidCallback? onChange;
  final VoidCallback? onExport;
  final bool showExport;

  @override
  Widget build(BuildContext context) {
    final buttons = [
      if (onChange != null)
        FilledButton.icon(
          style: HeroButtons.primary(),
          onPressed: onChange,
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Change rates'),
        ),
      if (showExport)
        OutlinedButton.icon(
          style: HeroButtons.secondary(),
          onPressed: onExport,
          icon: const Icon(Icons.download_outlined, size: 16),
          label: const Text('Export history'),
        ),
    ];
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HeroChip(label: 'Settings', icon: Icons.settings_outlined),
        const SizedBox(height: AppSpace.smd),
        Text('Currencies and rates',
            style: AppType.h2Page(color: AppColors.textOnDark)
                .copyWith(fontSize: 28)),
        const SizedBox(height: AppSpace.sm),
        Text('One rate table for the whole system. Every change is kept.',
            style: AppType.bodySmall(color: AppColors.textOnDarkMuted)),
        const SizedBox(height: AppSpace.xs2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 3),
              child: Icon(Icons.calendar_today_outlined,
                  size: 14, color: AppColors.heroAccent),
            ),
            const SizedBox(width: AppSpace.sm),
            Flexible(
              child: Text('Rates in force on ${pkLongDate(now)}',
                  style: AppType.bodySmall(color: AppColors.textOnDarkMuted)
                      .copyWith(fontSize: 13.5)),
            ),
          ],
        ),
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: AppSpace.md + 4),
          Wrap(
            spacing: AppSpace.sm2,
            runSpacing: AppSpace.sm2,
            children: buttons,
          ),
        ],
      ],
    );
    final tiles = _BandTiles(tiles: _tiles());
    return LayoutBuilder(builder: (context, c) {
      // On a phone the band pads like the dashboards' (20, not 24).
      final phone = c.maxWidth < 560;
      final inner = c.maxWidth - (phone ? 40 : 48);
      final Widget child = inner >= 1000
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: head),
                const SizedBox(width: AppSpace.xl),
                SizedBox(width: 560, child: tiles),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [head, const SizedBox(height: AppSpace.lg), tiles],
            );
      return phone
          ? ConsoleHero(
              padding: const EdgeInsets.all(AppSpace.md + 4), child: child)
          : ConsoleHero(child: child);
    });
  }

  List<({String label, String value, String? caption})> _tiles() {
    final live = table.isLive;
    return [
      for (final code in kRateCurrencies)
        () {
          final row = live ? table.rows[code] : null;
          if (row == null) {
            return (
              label: '$code · agency ROE',
              value: '—',
              caption: 'Not set yet',
            );
          }
          final due = isRateStale(row.reviewed.when, now);
          return (
            label: '$code · agency ROE',
            value: formatRate(row.agency),
            caption: 'Market rate ${formatRate(row.market)}'
                '${due ? ' · review due' : ''}',
          );
        }(),
      _reviewTile(),
    ];
  }

  /// The next weekly review: the first Monday after the latest review of
  /// the three currencies. While any currency is review due it says so
  /// instead, with when that currency was last reviewed.
  ({String label, String value, String? caption}) _reviewTile() {
    const label = 'Next weekly review';
    if (!table.isLive) {
      return (label: label, value: '—', caption: 'After the first rates');
    }
    final reviewed = {
      for (final c in kRateCurrencies) c: table.rows[c]?.reviewed.when,
    };
    DateTime? latestOf(Iterable<String> codes) {
      DateTime? latest;
      for (final c in codes) {
        final w = reviewed[c];
        if (w != null && (latest == null || w.isAfter(latest))) latest = w;
      }
      return latest;
    }

    final due = [
      for (final c in kRateCurrencies)
        if (isRateStale(reviewed[c], now)) c,
    ];
    if (due.isNotEmpty) {
      final last = latestOf(due);
      return (
        label: label,
        value: 'Due now',
        caption: last == null ? null : 'Last review ${pkDayTimeShort(last)}',
      );
    }
    final latest = latestOf(kRateCurrencies)!;
    return (
      label: label,
      value: pkDayMonth(nextWeeklyReview(latest)),
      caption: 'Monday. Last review ${pkDayTimeShort(latest)}',
    );
  }
}

/// The band's four glass panes: two to a row while every caption fits a
/// half-width pane on one line, otherwise one to a row. A pane's caption
/// is one line ([HeroStat]), and a cut "· review due" would hide the one
/// thing the pane is there to say.
class _BandTiles extends StatelessWidget {
  const _BandTiles({required this.tiles});

  final List<({String label, String value, String? caption})> tiles;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, c) {
      const gap = AppSpace.smd;
      final half = (c.maxWidth - gap) / 2;
      bool fits(String? caption) {
        if (caption == null || caption.isEmpty) return true;
        final painter = TextPainter(
          text: TextSpan(
              text: caption,
              // HeroStat's caption style.
              style: AppType.bodySmall(color: AppColors.textOnDarkFaint)
                  .copyWith(fontSize: 12)),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        // The pane's padding (16 + 16) and border (1 + 1), and a margin.
        return width <= half - 40;
      }

      final width = tiles.every((t) => fits(t.caption)) ? half : c.maxWidth;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final t in tiles)
            SizedBox(
              width: width,
              child: HeroStat(
                  label: t.label, value: t.value, caption: t.caption),
            ),
        ],
      );
    });
  }
}

// ── Cards ──────────────────────────────────────────────────────────────

/// A card's title and the sentence under it.
class _Title extends StatelessWidget {
  const _Title({required this.title, this.subtitle, this.icon});

  final String title;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 18, color: cc.textPrimary),
              ),
              const SizedBox(width: AppSpace.sm),
            ],
            Expanded(
              child: Text(title,
                  style: AppType.h3(color: cc.textPrimary)
                      .copyWith(fontSize: 16)),
            ),
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: AppSpace.xxs),
          Text(subtitle!,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 13)),
        ],
      ],
    );
  }
}

/// A white card with a title, for the plain cards of this page.
class _Panel extends StatelessWidget {
  const _Panel({required this.title, this.subtitle, required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(title: title, subtitle: subtitle),
          const SizedBox(height: AppSpace.smd),
          DefaultTextStyle.merge(
            style: AppType.bodySmall(color: cc.textSecondary),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

/// A quiet tinted box: the read-only notice, a failed read.
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.ink50,
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: cc.textSecondary),
          const SizedBox(width: AppSpace.sm2),
          Expanded(
            child: Text(text,
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontSize: 13.5)),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({this.text});

  final String? text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
      child: Row(
        children: [
          const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2)),
          if (text != null) ...[
            const SizedBox(width: AppSpace.smd),
            Expanded(
              child: Text(text!,
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ),
          ],
        ],
      ),
    );
  }
}

/// "SAR" on a tint: the currency code chip of the table and the cards.
class _CodeChip extends StatelessWidget {
  const _CodeChip(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    final base = code == 'PKR';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: base ? cc.mist : cc.gold100,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(code,
          style: AppType.labelSmall(
                  color: base ? cc.textSecondary : cc.gold700)
              .copyWith(fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

/// The two numbers and what each is for.
class _UsesCard extends StatelessWidget {
  const _UsesCard({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final uses = [
      const _Use(
        icon: Icons.account_balance_outlined,
        title: 'Market rate: what one unit costs us',
        text: "From the bank's rate sheet. Used for supplier costs and bills "
            'on the procurement desk. Later also for invoices in dirhams '
            'or dollars and the month-end check.',
      ),
      const _Use(
        icon: Icons.sell_outlined,
        title: 'Agency ROE: what we charge customers',
        text: 'Market rate plus your cushion, rounded up to the next Rs '
            "0.50. Used for prices: new quotations and the desk's customer "
            'prices. Later also booking lines and rupee invoices.',
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.ink50,
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 20, color: cc.gold600),
              const SizedBox(width: AppSpace.sm2),
              Expanded(
                child: Text(
                    'Two numbers for each currency, each with one job. '
                    'Customers always pay the PKR total.',
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w500)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          if (wide)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: uses[0]),
                  const SizedBox(width: AppSpace.smd),
                  Expanded(child: uses[1]),
                ],
              ),
            )
          else ...[
            uses[0],
            const SizedBox(height: AppSpace.sm2),
            uses[1],
          ],
        ],
      ),
    );
  }
}

class _Use extends StatelessWidget {
  const _Use({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 17, color: cc.textPrimary),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(title,
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Text(text,
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontSize: 12.5)),
        ],
      ),
    );
  }
}

/// Rates in force: a table on a wide screen, a card per currency on a
/// narrow one.
class _RatesInForce extends StatelessWidget {
  const _RatesInForce(
      {required this.table, required this.now, required this.wide});

  final RateTable table;
  final DateTime now;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Title(
            title: 'Rates in force',
            subtitle: 'PKR for one unit. A new rate applies from the minute '
                'it is saved.',
          ),
          const SizedBox(height: AppSpace.smd),
          if (wide) _table() else ..._cards(),
          Container(
            padding: const EdgeInsets.only(top: AppSpace.smd),
            decoration:
                BoxDecoration(border: Border(top: BorderSide(color: cc.line))),
            child: Text(
                'A new rate never changes a saved quotation, a confirmed '
                'booking, an invoice or a bill.',
                style: AppType.bodySmall(color: cc.textSecondary)
                    .copyWith(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }

  TextStyle get _figure => AppType.bodySmall(color: cc.textPrimary).copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()]);

  TextStyle get _small =>
      AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 12);

  TextStyle get _strong => AppType.bodySmall(color: cc.textPrimary)
      .copyWith(fontSize: 14, fontWeight: FontWeight.w600);

  Widget _status(String code, {required bool phone}) {
    final when = table.rows[code]?.reviewed.when;
    if (isRateStale(when, now)) return const StatusChip.followUp('Review due');
    return StatusChip.confirmed(
        'Reviewed ${phone ? pkDayMonth(when!) : pkDay(when!)}');
  }

  String _since(RateStamp stamp) {
    final w = stamp.when;
    return w == null ? '' : 'since ${pkDay(w)}';
  }

  Widget _cell(Widget child) => Padding(
        padding: const EdgeInsets.fromLTRB(0, AppSpace.smd, AppSpace.smd,
            AppSpace.smd),
        child: child,
      );

  Widget _pair(String top, TextStyle topStyle, String bottom) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(top, style: topStyle),
          if (bottom.isNotEmpty) Text(bottom, style: _small),
        ],
      );

  Widget _currencyCell(String code, String name, String sub) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
              padding: const EdgeInsets.only(top: 1),
              child: _CodeChip(code)),
          const SizedBox(width: AppSpace.sm2),
          Expanded(child: _pair(name, _strong, sub)),
        ],
      );

  Widget _table() {
    TableRow row(List<Widget> cells, {bool header = false}) => TableRow(
          decoration: header
              ? null
              : BoxDecoration(border: Border(top: BorderSide(color: cc.line))),
          children: [for (final c in cells) _cell(c)],
        );
    final head = AppType.bodySmall(color: cc.textTertiary)
        .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600);
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(1.35),
        1: FlexColumnWidth(1),
        2: FlexColumnWidth(1),
        3: FlexColumnWidth(0.85),
        4: IntrinsicColumnWidth(),
      },
      children: [
        row(header: true, [
          Text('Currency', style: head),
          Text('Market rate · for costs', style: head),
          Text('Agency ROE · for prices', style: head),
          Text('Gap', style: head),
          Text('Status', style: head),
        ]),
        for (final code in kRateCurrencies)
          () {
            final r = table.rows[code];
            return row([
              _currencyCell(code, _names[code]!, 'PKR for 1 $code'),
              r == null
                  ? _pair('—', _figure, '')
                  : _pair(formatRate(r.market), _figure, _since(r.marketSet)),
              r == null
                  ? _pair('—', _figure, '')
                  : _pair(formatRate(r.agency), _figure, _since(r.agencySet)),
              r == null
                  ? _pair('—', _strong, '')
                  : _pair('Rs ${formatRate(r.gap)}', _strong,
                      '${r.gapPercent.toStringAsFixed(1)}% cushion'),
              _status(code, phone: false),
            ]);
          }(),
        row([
          _currencyCell('PKR', 'Pakistani rupee', 'Books are in rupees'),
          _pair('1', _figure, ''),
          _pair('1', _figure, ''),
          Text('None', style: _small),
          const StatusChip.draft('Base currency'),
        ]),
      ],
    );
  }

  List<Widget> _cards() {
    Widget card(Widget child) => Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.smd),
          decoration:
              BoxDecoration(border: Border(top: BorderSide(color: cc.line))),
          child: child,
        );
    Widget header(String code, String name, Widget chip) => Row(
          children: [
            _CodeChip(code),
            const SizedBox(width: AppSpace.sm2),
            Expanded(child: Text(name, style: _strong)),
            const SizedBox(width: AppSpace.sm),
            chip,
          ],
        );
    Widget figure(String label, String value) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: _small),
            const SizedBox(height: AppSpace.xxs),
            Text(value, style: _figure),
          ],
        );
    return [
      for (final code in kRateCurrencies)
        () {
          final r = table.rows[code];
          final market = r?.marketSet.when;
          final agency = r?.agencySet.when;
          return card(Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header(code, _names[code]!, _status(code, phone: true)),
              const SizedBox(height: AppSpace.sm2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                      child: figure('Market rate · costs',
                          r == null ? '—' : formatRate(r.market))),
                  const SizedBox(width: AppSpace.smd),
                  Expanded(
                      child: figure('Agency ROE · prices',
                          r == null ? '—' : formatRate(r.agency))),
                ],
              ),
              if (r != null && market != null && agency != null) ...[
                const SizedBox(height: AppSpace.sm2),
                Text(
                    'Gap Rs ${formatRate(r.gap)} '
                    '(${r.gapPercent.toStringAsFixed(1)}%). Market rate '
                    'since ${pkDay(market)}, ROE since ${pkDay(agency)}.',
                    style: _small),
              ],
            ],
          ));
        }(),
      card(Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header('PKR', 'Pakistani rupee',
              const StatusChip.draft('Base currency')),
          const SizedBox(height: AppSpace.sm2),
          Text('Always 1. The books are kept in rupees.', style: _small),
        ],
      )),
    ];
  }
}

/// One save in the history: when, who and why, and what it did to the
/// currency the list is filtered to (every currency in it under All).
class _HistoryLine extends StatelessWidget {
  const _HistoryLine({required this.entry, required this.code});

  final RateLogEntry entry;

  /// Null under All.
  final String? code;

  @override
  Widget build(BuildContext context) {
    final changes = [
      for (final c in entry.changes)
        if (code == null || c.code == code) c,
    ];
    final who = [
      if (entry.byName.isNotEmpty) entry.byName,
      if (entry.reason.isNotEmpty) entry.reason,
    ].join(' · ');
    final when = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_when(entry.at),
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
        if (who.isNotEmpty)
          Text(who,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 12)),
      ],
    );
    final what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in changes)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            child: Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (code == null) _CodeChip(c.code),
                ..._phrases(c),
              ],
            ),
          ),
        if (entry.note.isNotEmpty)
          Text(entry.note,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 12.5)),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.smd),
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: cc.line))),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [when, const SizedBox(height: AppSpace.xs), what],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 172, child: when),
            const SizedBox(width: AppSpace.md),
            Expanded(child: what),
          ],
        );
      }),
    );
  }

  List<Widget> _phrases(RateChange c) {
    final plain = AppType.bodySmall(color: cc.textSecondary)
        .copyWith(fontSize: 13);
    final bold = plain.copyWith(
        color: cc.textPrimary, fontWeight: FontWeight.w600);
    final quiet = plain.copyWith(color: cc.textTertiary);
    Widget rich(List<TextSpan> spans) =>
        Text.rich(TextSpan(style: plain, children: spans));
    List<TextSpan> number(String what, double? from, double to,
        {required bool delta}) {
      if (from == null) {
        return [
          TextSpan(text: '$what '),
          TextSpan(text: formatRate(to), style: bold),
          const TextSpan(text: ' (first rate)'),
        ];
      }
      final move = rateToUnits(to) - rateToUnits(from);
      if (move == 0) {
        return [
          TextSpan(text: '$what '),
          TextSpan(text: formatRate(to), style: bold),
          const TextSpan(text: ', no change'),
        ];
      }
      return [
        TextSpan(text: '$what ${formatRate(from)} › '),
        TextSpan(text: formatRate(to), style: bold),
        if (delta)
          TextSpan(
              text: ' (${move > 0 ? '+' : '-'}'
                  '${formatRate(unitsToRate(move.abs()))})',
              style: quiet),
      ];
    }

    final gap = unitsToRate(rateToUnits(c.agencyTo) - rateToUnits(c.marketTo));
    return [
      rich(number('Market rate', c.marketFrom, c.marketTo, delta: true)),
      rich(number('Agency ROE', c.agencyFrom, c.agencyTo, delta: false)),
      rich([TextSpan(text: 'Gap Rs ${formatRate(gap)}')]),
    ];
  }
}

class _WhoMayCard extends StatelessWidget {
  const _WhoMayCard();

  @override
  Widget build(BuildContext context) {
    const lines = [
      (Icons.verified_user_outlined,
          'Today: the owner accounts change both numbers.'),
      (Icons.gavel_outlined,
          'Once the new database rules are published: agency ROE, you or '
              'one deputy you name; market rate, you or the accounts '
              'manager.'),
      (Icons.group_outlined,
          'Everyone else: can see the rates, cannot change them.'),
      (Icons.history, 'Every change is kept with who, when and why.'),
    ];
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Title(
              title: 'Who may change rates', icon: Icons.shield_outlined),
          const SizedBox(height: AppSpace.smd),
          for (final (icon, text) in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(icon, size: 16, color: cc.gold600),
                  ),
                  const SizedBox(width: AppSpace.sm2),
                  Expanded(
                    child: Text(text,
                        style: AppType.bodySmall(color: cc.textSecondary)
                            .copyWith(fontSize: 13)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WebsiteCard extends StatelessWidget {
  const _WebsiteCard({required this.onOpen});

  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.ink50,
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.language, size: 20, color: cc.gold600),
          const SizedBox(width: AppSpace.sm2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Website "≈" prices stay separate',
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: AppSpace.xs),
                Text(
                    'Visitors can switch the website to see rough prices in '
                    'other currencies. Those display rates are not money. '
                    'They keep their own small table, in Settings › Website '
                    'display rates.',
                    style: AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontSize: 13)),
                if (onOpen != null) ...[
                  const SizedBox(height: AppSpace.xs),
                  TextButton(
                    onPressed: onOpen,
                    child: const Text('Open Website display rates'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Fields ─────────────────────────────────────────────────────────────

/// A label above a box, the console's form grammar (MoneyField): the
/// label wraps on a narrow dialog instead of being cut inside the box.
class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.helper,
    this.number = false,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? helper;
  final bool number;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label,
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: AppSpace.xs2),
        TextField(
          controller: controller,
          onChanged: onChanged,
          keyboardType: number
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          style: AppType.bodySmall(color: cc.textPrimary).copyWith(
              fontSize: 14,
              fontFeatures:
                  number ? const [FontFeature.tabularFigures()] : null),
          decoration: InputDecoration(
            isDense: true,
            constraints: const BoxConstraints(minHeight: 48),
            hintText: hint,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm)),
          ),
        ),
        if (helper != null) ...[
          const SizedBox(height: AppSpace.xs),
          Text(helper!,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 12)),
        ],
      ],
    );
  }
}

/// The suggested agency ROE for what is typed, and "Use suggested".
class _SuggestionBox extends StatelessWidget {
  const _SuggestionBox({
    required this.market,
    required this.cushion,
    required this.onUse,
  });

  final String market;
  final String cushion;
  final ValueChanged<String> onUse;

  @override
  Widget build(BuildContext context) {
    final s = _suggestion(market, cushion);
    return Container(
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.gold100,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Suggested agency ROE',
              style: AppType.bodySmall(color: cc.gold700)
                  .copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
          Text(s?.roe ?? '—',
              style: AppType.bodySmall(color: cc.textPrimary).copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          if (s != null)
            Text(s.sentence,
                style: AppType.bodySmall(color: cc.textSecondary)
                    .copyWith(fontSize: 12)),
          const SizedBox(height: AppSpace.xs),
          TextButton(
            onPressed: s == null ? null : () => onUse(s.roe),
            child: const Text('Use suggested'),
          ),
        ],
      ),
    );
  }
}

/// "Check the new rate": the numbers that moved by more than 5%, before
/// anything is saved. True to save.
Future<bool> _confirmBigMoves(BuildContext context, List<String> lines) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Check the new rate'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Text(l, style: AppType.body(color: cc.textSecondary)),
            ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes, save it')),
      ],
    ),
  );
  return ok ?? false;
}

// ── Change rates ───────────────────────────────────────────────────────

/// One currency at a time: its market rate, the cushion, the suggested
/// and the new agency ROE, a reason and a note. Pops the history entry
/// the save wrote.
class _ChangeRatesDialog extends StatefulWidget {
  const _ChangeRatesDialog({
    required this.table,
    required this.me,
    required this.save,
    required this.now,
  });

  final RateTable table;
  final StaffMember me;
  final RateSaver save;
  final DateTime Function() now;

  @override
  State<_ChangeRatesDialog> createState() => _ChangeRatesDialogState();
}

class _ChangeRatesDialogState extends State<_ChangeRatesDialog> {
  String _code = 'SAR';
  final _market = TextEditingController();
  final _cushion = TextEditingController();
  final _agency = TextEditingController();
  final _reason = TextEditingController();
  final _note = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fill(_code);
  }

  @override
  void dispose() {
    _market.dispose();
    _cushion.dispose();
    _agency.dispose();
    _reason.dispose();
    _note.dispose();
    super.dispose();
  }

  /// The numbers in force for [code].
  void _fill(String code) {
    final row = widget.table.rows[code];
    _market.text = row == null ? '' : formatRate(row.market);
    _cushion.text = formatCushion(row?.cushion ?? kDefaultCushion[code] ?? 0);
    _agency.text = row == null ? '' : formatRate(row.agency);
  }

  RateEdit _edit() => RateEdit(
        lines: [
          RateEditLine(
            code: _code,
            market: _market.text,
            agency: _agency.text,
            cushion: _cushion.text,
          ),
        ],
        reason: _reason.text,
        note: _note.text,
        openedVersion: widget.table.version,
        first: false,
      );

  /// "The SAR market rate moves by 6.2% (74.92 › 79.55). Is that right?"
  /// for each number of the currency that moves by more than 5%.
  List<String> _bigMoves() {
    final row = widget.table.rows[_code];
    if (row == null) return const [];
    return [
      for (final (what, before, typed) in [
        ('market rate', row.market, _market.text),
        ('agency ROE', row.agency, _agency.text),
      ])
        if (parseRateUnits(typed) case final to?)
          if (_bigMove(rateToUnits(before), to) case final pct?)
            'The $_code $what moves by $pct (${formatRate(before)} › '
                '${formatRate(unitsToRate(to))}). Is that right?',
    ];
  }

  Future<void> _submit() async {
    final edit = _edit();
    // The same decision the transaction makes, so a refusal is shown
    // here, under the fields, before anything is sent.
    final check = applyRateEdit(widget.table, edit,
        by: widget.me.email, byName: widget.me.name, now: widget.now());
    if (check case RateEditRefused(:final message)) {
      setState(() => _error = message);
      return;
    }
    final moves = _bigMoves();
    if (moves.isNotEmpty && !await _confirmBigMoves(context, moves)) return;
    if (!mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final entry = await widget.save(edit);
      if (mounted) Navigator.of(context).pop(entry);
    } on RateSaveRefused catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _sentenceSaveFailed;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Ideal width 520; on a phone, the width the dialog has.
    final width =
        math.min(520.0, MediaQuery.sizeOf(context).width - 128).toDouble();
    return AlertDialog(
      title: const Text('Change rates'),
      content: SizedBox(
        width: math.max(width, 200),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Currency',
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: AppSpace.xs2),
              DropdownButtonFormField<String>(
                initialValue: _code,
                isExpanded: true,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm)),
                ),
                items: [
                  for (final c in kRateCurrencies)
                    DropdownMenuItem(
                        value: c, child: Text('$c · ${_names[c]}')),
                ],
                onChanged: _saving
                    ? null
                    : (c) {
                        if (c == null || c == _code) return;
                        setState(() {
                          _code = c;
                          _error = null;
                          _fill(c);
                        });
                      },
              ),
              const SizedBox(height: AppSpace.smd),
              _Field(
                label: 'Market rate today (PKR for 1 $_code)',
                controller: _market,
                helper: "From the bank's rate sheet.",
                number: true,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpace.smd),
              _Field(
                label: 'Your cushion (Rs)',
                controller: _cushion,
                number: true,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpace.smd),
              _SuggestionBox(
                market: _market.text,
                cushion: _cushion.text,
                onUse: (roe) => setState(() => _agency.text = roe),
              ),
              const SizedBox(height: AppSpace.smd),
              _Field(
                  label: 'New agency ROE', controller: _agency, number: true),
              const SizedBox(height: AppSpace.smd),
              _Field(
                  label: 'Reason', controller: _reason, hint: 'Weekly review'),
              const SizedBox(height: AppSpace.smd),
              _Field(
                label: 'Note (optional)',
                controller: _note,
                hint: 'Bank rate sheet of 7 Dec.',
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.smd),
                Text(_error!,
                    style: AppType.bodySmall(color: cc.error)
                        .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: AppSpace.smd),
              Container(
                padding: const EdgeInsets.all(AppSpace.smd),
                decoration: BoxDecoration(
                  color: cc.ink50,
                  border: Border.all(color: cc.line),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                    'From the minute you save, new quotations and new desk '
                    'prices use this rate. Nothing already saved changes.',
                    style: AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontSize: 12.5)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save new rate'),
        ),
      ],
    );
  }
}

// ── The first rates ────────────────────────────────────────────────────

/// The owner's card in place of "Rates in force" until the first save:
/// both numbers for all three currencies, one reason, one save.
class _FirstRatesCard extends StatefulWidget {
  const _FirstRatesCard({
    super.key,
    required this.table,
    required this.legacy,
    required this.me,
    required this.save,
    required this.now,
    required this.onSaved,
  });

  final RateTable table;

  /// The desk's old table, for the reference line and the 5% check.
  final AsyncValue<FxRates> legacy;
  final StaffMember me;
  final RateSaver save;
  final DateTime Function() now;
  final ValueChanged<RateLogEntry> onSaved;

  @override
  State<_FirstRatesCard> createState() => _FirstRatesCardState();
}

class _FirstRatesCardState extends State<_FirstRatesCard> {
  late final Map<String, ({
    TextEditingController market,
    TextEditingController cushion,
    TextEditingController agency,
  })> _rows = {
    for (final c in kRateCurrencies)
      c: (
        market: TextEditingController(),
        cushion:
            TextEditingController(text: formatCushion(kDefaultCushion[c]!)),
        agency: TextEditingController(),
      ),
  };
  final _reason = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final r in _rows.values) {
      r.market.dispose();
      r.cushion.dispose();
      r.agency.dispose();
    }
    _reason.dispose();
    super.dispose();
  }

  RateEdit _edit() => RateEdit(
        lines: [
          for (final c in kRateCurrencies)
            RateEditLine(
              code: c,
              market: _rows[c]!.market.text,
              agency: _rows[c]!.agency.text,
              cushion: _rows[c]!.cushion.text,
            ),
        ],
        reason: _reason.text,
        openedVersion: widget.table.version,
        first: true,
      );

  /// The old table's number for [code]: what it holds, else the built-in
  /// number the server used for it. Null while the old table is unknown.
  double? _old(String code) {
    final old = widget.legacy.value;
    if (old == null || widget.legacy.hasError) return null;
    return old.all[code] ?? _oldDeskBuiltIn[code];
  }

  /// "The SAR market rate (79.55) is 7.5% away from the desk's old table
  /// (74.00). Is that right?" for each typed market rate more than 5%
  /// from the old table's number.
  List<String> _bigMoves() => [
        for (final c in kRateCurrencies)
          if (_old(c) case final old?)
            if (parseRateUnits(_rows[c]!.market.text) case final to?)
              if (_bigMove(rateToUnits(old), to) case final pct?)
                'The $c market rate (${formatRate(unitsToRate(to))}) is $pct '
                    "away from the desk's old table (${formatRate(old)}). Is "
                    'that right?',
      ];

  Future<void> _submit() async {
    final edit = _edit();
    final check = applyRateEdit(widget.table, edit,
        by: widget.me.email, byName: widget.me.name, now: widget.now());
    if (check case RateEditRefused(:final message)) {
      setState(() => _error = message);
      return;
    }
    final moves = _bigMoves();
    if (moves.isNotEmpty && !await _confirmBigMoves(context, moves)) return;
    if (!mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final entry = await widget.save(edit);
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onSaved(entry);
    } on RateSaveRefused catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _sentenceSaveFailed;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final old = widget.legacy.hasError ? null : widget.legacy.value;
    final extra = old == null
        ? const <String>[]
        : ([
            for (final k in old.all.keys)
              if (k != 'PKR' && !kRateCurrencies.contains(k)) k,
          ]..sort());
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Title(title: 'Type the first rates'),
          const SizedBox(height: AppSpace.xs),
          Text(
              'No rates yet. Until you save the first rates, new quotations '
              'start at ROE 77 and the procurement desk keeps its old rate '
              'table. Type all three currencies; nothing is copied from the '
              'old tables.',
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontSize: 13)),
          for (final c in kRateCurrencies) _currency(c),
          const SizedBox(height: AppSpace.md),
          _Field(label: 'Reason', controller: _reason, hint: 'First rates'),
          if (old != null) ...[
            const SizedBox(height: AppSpace.smd),
            Text(
                "The desk's old table, for reference only: "
                '${[
                  for (final c in kRateCurrencies)
                    old.all[c] == null
                        ? '$c ${formatRateShort(_oldDeskBuiltIn[c]!)} (built-in)'
                        : '$c ${formatRateShort(old.all[c]!)}',
                ].join(' · ')}. It is kept as it is, read only.',
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 12.5)),
            for (final code in extra)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.xs),
                child: Text(
                    'The old table also has $code. After you save, a new '
                    '$code quote has no rate and cannot be approved.',
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 12.5)),
              ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpace.smd),
            Text(_error!,
                style: AppType.bodySmall(color: cc.error)
                    .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: AppSpace.md),
          Wrap(
            children: [
              FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: const Icon(Icons.save_outlined, size: 16),
                label: const Text('Save the first rates'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _currency(String code) {
    final r = _rows[code]!;
    final s = _suggestion(r.market.text, r.cushion.text);
    final market = _Field(
      label: 'Market rate (PKR for 1 $code)',
      controller: r.market,
      number: true,
      onChanged: (_) => setState(() {}),
    );
    final cushion = _Field(
      label: 'Cushion (Rs)',
      controller: r.cushion,
      number: true,
      onChanged: (_) => setState(() {}),
    );
    final agency = _Field(label: 'Agency ROE', controller: r.agency, number: true);
    final suggestion = Wrap(
      spacing: AppSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Suggested agency ROE ${s?.roe ?? '—'}',
            style: AppType.bodySmall(color: cc.gold700)
                .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
        TextButton(
          onPressed: s == null
              ? null
              : () => setState(() => r.agency.text = s.roe),
          child: const Text('Use suggested'),
        ),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.md),
      padding: const EdgeInsets.only(top: AppSpace.smd),
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: cc.line))),
      child: LayoutBuilder(builder: (context, c) {
        final fields = c.maxWidth >= 600
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: market),
                  const SizedBox(width: AppSpace.smd),
                  Expanded(child: cushion),
                  const SizedBox(width: AppSpace.smd),
                  Expanded(child: agency),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  market,
                  const SizedBox(height: AppSpace.sm2),
                  cushion,
                  const SizedBox(height: AppSpace.sm2),
                  agency,
                ],
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$code · ${_names[code]}',
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppSpace.sm),
            fields,
            const SizedBox(height: AppSpace.xs),
            suggestion,
          ],
        );
      }),
    );
  }
}
