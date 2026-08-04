import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/analytics.dart';
import '../../core/currency/app_currency.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/responsive.dart';
import '../../data/models/travel_package.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Shortlist — the thing every traveler already does in three browser tabs,
/// done properly inside the site.
///
/// People do not book the first Umrah package they see. They open several,
/// lose track of which had the closer hotel, and end up messaging "the one
/// with the 5-star in Makkah, 14 nights?" — which is a slow, error-prone
/// way for the office to work out what they mean.
///
/// So: pick up to four, compare them side by side on the fields that
/// actually decide it, and send the exact list to WhatsApp as a message
/// the agent can act on without a round of clarifying questions.
///
/// Deliberately session-only. Persisting it would mean either a login
/// wall in front of a browsing gesture or a consent banner for storage,
/// and neither earns its cost for a list you build in one sitting.
/// ─────────────────────────────────────────────────────────────────────────

/// Above four, the comparison stops fitting on a laptop without either a
/// horizontal scroll or type small enough to defeat the purpose. Four is
/// also about the point past which people stop comparing and start
/// collecting.
const kShortlistMax = 4;

class ShortlistNotifier extends Notifier<List<TravelPackage>> {
  @override
  List<TravelPackage> build() => const [];

  bool contains(String id) => state.any((p) => p.id == id);

  /// Returns false when the add was rejected because the list is full,
  /// so the caller can say so rather than failing silently.
  bool toggle(TravelPackage p) {
    if (contains(p.id)) {
      state = [...state.where((e) => e.id != p.id)];
      return true;
    }
    if (state.length >= kShortlistMax) return false;
    state = [...state, p];
    Analytics.shortlistAdd(p.id);
    return true;
  }

  void remove(String id) =>
      state = [...state.where((e) => e.id != id)];

  void clear() => state = const [];
}

final shortlistProvider =
    NotifierProvider<ShortlistNotifier, List<TravelPackage>>(
        ShortlistNotifier.new);

/// ─────────────────────────────────────────────────────────────────────────
/// The toggle that lives on a package card.
/// ─────────────────────────────────────────────────────────────────────────
class ShortlistButton extends ConsumerWidget {
  const ShortlistButton({super.key, required this.package, this.onDark = true});

  final TravelPackage package;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(shortlistProvider);
    final selected = list.any((p) => p.id == package.id);
    final full = !selected && list.length >= kShortlistMax;

    return Tooltip(
      message: selected
          ? 'Remove from comparison'
          : full
              ? 'Comparison is full ($kShortlistMax packages)'
              : 'Add to comparison',
      // The Semantics below is the accessible name; without this the
      // tooltip contributes a duplicate node.
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: selected,
        enabled: !full,
        label: selected
            ? 'Remove ${package.title} from comparison'
            : 'Add ${package.title} to comparison',
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              final ok = ref.read(shortlistProvider.notifier).toggle(package);
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                        'You can compare up to $kShortlistMax packages — '
                        'remove one first.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: AnimatedContainer(
              duration: AppMotion.fast,
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected
                    ? AppColors.gold500
                    : AppColors.ink950.withValues(alpha: 0.55),
                border: Border.all(
                    color:
                        selected ? AppColors.gold300 : AppColors.lineOnDark),
              ),
              // The icon swaps rather than just recoloring: on a photo
              // background a tint change alone is easy to miss.
              child: Icon(
                selected ? Icons.check_rounded : Icons.add_rounded,
                size: 19,
                color: full ? AppColors.textOnDarkFaint : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────
/// The tray. Slides up from the bottom the moment something is picked and
/// stays out of the way until then — it is mounted app-wide but occupies
/// nothing while the list is empty.
/// ─────────────────────────────────────────────────────────────────────────
class ShortlistTray extends ConsumerWidget {
  const ShortlistTray({super.key, this.bottomInset = 0});

  /// Height of anything already pinned to the bottom (the mobile action
  /// bar), so the tray sits above it instead of underneath.
  final double bottomInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(shortlistProvider);
    final mobile = context.isMobile;

    return AnimatedSlide(
      offset: list.isEmpty ? const Offset(0, 1.4) : Offset.zero,
      duration: AppMotion.base,
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: list.isEmpty ? 0 : 1,
        duration: AppMotion.fast,
        child: IgnorePointer(
          ignoring: list.isEmpty,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                AppSpace.md, 0, AppSpace.md, bottomInset + AppSpace.md),
            // heightFactor: 1 shrink-wraps vertically. Without it this
            // Align sits in the unbounded height of a bottom-anchored
            // Positioned and resolves to infinity, which renders as
            // nothing at all.
            child: Align(
              alignment: Alignment.bottomCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Material(
                  elevation: 14,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  color: AppColors.ink900,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpace.lg, AppSpace.md, AppSpace.md, AppSpace.md),
                    // One row on a laptop, two on a phone. Side by side
                    // at 390px the label column is squeezed between
                    // Clear and Compare until "1 of 4 selected" wraps to
                    // two lines and the subtitle ellipsises to
                    // "Compare …", which says nothing at all.
                    child: mobile
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${list.length} of $kShortlistMax '
                                      'selected',
                                      style: AppType.button()
                                          .copyWith(color: Colors.white),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => ref
                                        .read(shortlistProvider.notifier)
                                        .clear(),
                                    child: Text('Clear',
                                        style: AppType.button().copyWith(
                                            color: AppColors.gold300)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpace.sm),
                              GoldButton(
                                label: 'Compare packages',
                                icon: Icons.compare_arrows,
                                onPressed: () => showShortlistSheet(context),
                              ),
                            ],
                          )
                        : Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${list.length} of $kShortlistMax selected',
                                style: AppType.button()
                                    .copyWith(color: Colors.white),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                list.map((p) => p.title).join('  ·  '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.bodySmall(
                                        color: AppColors.textOnDarkMuted)
                                    .copyWith(fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        TextButton(
                          onPressed: () =>
                              ref.read(shortlistProvider.notifier).clear(),
                          child: Text('Clear',
                              style: AppType.button()
                                  .copyWith(color: AppColors.gold300)),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        GoldButton(
                          label: 'Compare packages',
                          icon: Icons.compare_arrows,
                          onPressed: () => showShortlistSheet(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showShortlistSheet(BuildContext context) {
  Analytics.shortlistCompare();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    // Material caps modal sheets at 640 on wide screens, which is fine
    // for a menu and far too narrow for four columns of comparison.
    constraints: const BoxConstraints(maxWidth: 1180),
    builder: (_) => const _ShortlistSheet(),
  );
}

class _ShortlistSheet extends ConsumerWidget {
  const _ShortlistSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(shortlistProvider);
    final currency = ref.watch(currencyProvider);
    final rates = ref.watch(currencyRatesProvider).value ?? const {};

    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, controller) => Container(
        decoration: const BoxDecoration(
          color: AppColors.paper,
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AppSpace.sm),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, AppSpace.md, AppSpace.sm, AppSpace.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      headingLevel: 2,
                      child: Text('Compare your shortlist',
                          style: AppType.h2()),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close comparison',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text('Nothing selected yet.',
                          style: AppType.body(
                              color: AppColors.textSecondary)),
                    )
                  : SingleChildScrollView(
                      controller: controller,
                      // Bottom padding clears the pinned WhatsApp bar,
                      // which would otherwise sit on top of the last
                      // row rather than after it.
                      padding: const EdgeInsets.fromLTRB(
                          AppSpace.lg, 0, AppSpace.lg, 96),
                      child: _CompareTable(
                          list: list, currency: currency, rates: rates),
                    ),
            ),
            if (list.isNotEmpty)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.lg, 0,
                      AppSpace.lg, AppSpace.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Send this exact list to our team — no need to '
                          'describe which ones you mean.',
                          style: AppType.bodySmall(
                                  color: AppColors.textSecondary)
                              .copyWith(fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      GoldButton(
                        label: 'Send on WhatsApp',
                        icon: Icons.chat,
                        onPressed: () {
                          openWhatsApp(
                            source: 'shortlist',
                            message: _whatsappMessage(list),
                          );
                          Navigator.of(context).pop();
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A message the office can act on directly. Prices are stated as
/// "listed" rather than quoted, because the site figure is a starting
/// point and the final one depends on dates and occupancy — promising
/// otherwise in the customer's own outgoing message would be the wrong
/// place to create an expectation.
String _whatsappMessage(List<TravelPackage> list) {
  final b = StringBuffer()
    ..writeln('Assalam o Alaikum! I am comparing these packages on your '
        'website and would like your advice:')
    ..writeln();
  for (final (i, p) in list.indexed) {
    b.writeln('${i + 1}. ${p.title}');
    b.writeln('   ${p.nights} nights · listed from PKR '
        '${_grouped(p.pricePkr)}');
    if (p.makkahHotel != null && p.makkahHotel!.isNotEmpty) {
      b.writeln('   Makkah: ${p.makkahHotel}');
    }
    if (p.madinahHotel != null && p.madinahHotel!.isNotEmpty) {
      b.writeln('   Madinah: ${p.madinahHotel}');
    }
    b.writeln();
  }
  b.write('Could you tell me which suits my dates and what the final cost '
      'would be?');
  return b.toString();
}

String _grouped(int n) {
  final s = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// The comparison itself. One column per package, one row per decision
/// field — and a row is only drawn when at least one package has a value
/// for it, so an empty "Madinah hotel" line never pads the table.
class _CompareTable extends ConsumerWidget {
  const _CompareTable({
    required this.list,
    required this.currency,
    required this.rates,
  });

  final List<TravelPackage> list;
  final AppCurrency currency;
  final Map<String, double> rates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = <(String, List<String>)>[
      ('Price from', [for (final p in list) _price(p)]),
      ('Nights', [for (final p in list) '${p.nights}']),
      ('Type', [for (final p in list) p.type.isEmpty ? '—' : p.type]),
      (
        'Makkah hotel',
        [for (final p in list) _orDash(p.makkahHotel)],
      ),
      (
        'Madinah hotel',
        [for (final p in list) _orDash(p.madinahHotel)],
      ),
      (
        'Included',
        [
          for (final p in list)
            p.inclusions.isEmpty ? '—' : p.inclusions.join('\n')
        ],
      ),
      (
        'Not included',
        [
          for (final p in list)
            p.exclusions.isEmpty ? '—' : p.exclusions.join('\n')
        ],
      ),
    ].where((r) => r.$2.any((v) => v != '—')).toList();

    // Below this the columns are too narrow to read, so the table turns
    // into one stacked block per package. Cramming four columns onto a
    // phone would make the comparison unusable, which is the one thing
    // this screen cannot afford.
    final stacked = MediaQuery.sizeOf(context).width < 720;

    if (stacked) {
      return Column(
        children: [
          for (final (i, p) in list.indexed) ...[
            _StackedCard(package: p, rows: rows, index: i),
            const SizedBox(height: AppSpace.md),
          ],
        ],
      );
    }

    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      columnWidths: {
        0: const FixedColumnWidth(132),
        for (var i = 0; i < list.length; i++)
          i + 1: const FlexColumnWidth(1),
      },
      border: TableBorder(
        horizontalInside: BorderSide(color: AppColors.line),
      ),
      children: [
        TableRow(
          children: [
            const SizedBox.shrink(),
            for (final p in list) _HeaderCell(package: p),
          ],
        ),
        for (final (label, values) in rows)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    vertical: AppSpace.md, horizontal: 4),
                child: Text(label,
                    style: AppType.bodySmall(color: AppColors.textTertiary)
                        .copyWith(fontWeight: FontWeight.w700)),
              ),
              for (final v in values)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      vertical: AppSpace.md, horizontal: AppSpace.sm),
                  child: Text(v, style: AppType.bodySmall()),
                ),
            ],
          ),
      ],
    );
  }

  String _price(TravelPackage p) => 'PKR ${_grouped(p.pricePkr)}';

  static String _orDash(String? v) =>
      (v == null || v.isEmpty) ? '—' : v;
}

class _HeaderCell extends ConsumerWidget {
  const _HeaderCell({required this.package});
  final TravelPackage package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.sm, 0, AppSpace.sm, AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(package.title,
              style: AppType.h3().copyWith(fontSize: 15), maxLines: 3),
          const SizedBox(height: 6),
          Row(
            children: [
              TextButton(
                style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32)),
                onPressed: () {
                  Navigator.of(context).pop();
                  context.go('/packages/${package.id}');
                },
                child: const Text('Open'),
              ),
              const SizedBox(width: AppSpace.sm),
              TextButton(
                style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32)),
                onPressed: () => ref
                    .read(shortlistProvider.notifier)
                    .remove(package.id),
                child: Text('Remove',
                    style: TextStyle(color: AppColors.textTertiary)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StackedCard extends ConsumerWidget {
  const _StackedCard({
    required this.package,
    required this.rows,
    required this.index,
  });

  final TravelPackage package;
  final List<(String, List<String>)> rows;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _HeaderCell(package: package),
          const Divider(height: AppSpace.lg),
          for (final (label, values) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm + 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 116,
                    child: Text(label,
                        style: AppType.bodySmall(
                                color: AppColors.textTertiary)
                            .copyWith(fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    child: Text(values[index], style: AppType.bodySmall()),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
