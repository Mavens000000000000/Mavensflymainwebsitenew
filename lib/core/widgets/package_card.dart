import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models/travel_package.dart';
import '../../features/shortlist/shortlist.dart';
import '../currency/app_currency.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../i18n/app_lang.dart';
import 'geometric_pattern.dart';
import 'hover_lift.dart';
import 'smart_image.dart';

final _pkr =
    NumberFormat.currency(locale: 'en_PK', symbol: 'PKR ', decimalDigits: 0);
final _plain = NumberFormat('#,##0', 'en_PK');

String formatPkr(int amount) => _pkr.format(amount);

/// Editorial price lockup: small gold currency code over a serif amount.
/// Converts from PKR into the visitor's selected display currency.
class PriceText extends ConsumerWidget {
  const PriceText(
      {super.key,
      required this.amount,
      this.size = 26,
      this.onDark = false});

  final int amount;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(currencyProvider);
    final rates =
        ref.watch(currencyRatesProvider).value ?? const <String, double>{};
    final value = convertFromPkr(amount, currency, rates);
    final approx = currency == AppCurrency.pkr ? '' : '≈ ';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(currency.code,
            style: AppType.eyebrow(
                    color: onDark ? AppColors.gold300 : AppColors.gold600)
                .copyWith(fontSize: size * 0.42, letterSpacing: 1.4)),
        const SizedBox(width: 6),
        Text('$approx${_plain.format(value.round())}',
            style: AppType.price().copyWith(
                fontSize: size,
                color: onDark ? Colors.white : null)),
      ],
    );
  }
}

class PackageCard extends ConsumerWidget {
  const PackageCard(
      {super.key, required this.package, this.highlight = false});

  final TravelPackage package;

  /// Marks this card as the lead of the list it appears in — the one
  /// that carries the MOST POPULAR flag. Defaults to false so a grid of
  /// eight packages does not badge five of them; the caller decides
  /// which single card earns it, per list.
  final bool highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    final isUmrah = package.category == PackageCategory.umrah;
    // The compare toggle is a SIBLING of the card, not a child of it.
    //
    // A Semantics node carrying `button: true` merges every descendant
    // into itself unless it asks for explicit children — so nesting the
    // toggle inside HoverLift produced one giant node whose label was
    // "Add … to comparison MOST POPULAR 9 nights / 10 days PKR 425,000
    // …", and the toggle had no node of its own for a screen reader or
    // keyboard to reach. Lifting it out of that subtree gives both
    // controls a proper node while landing it in exactly the same place
    // on screen.
    return Stack(
      children: [
        HoverLift(
      goldBorderOnHover: true,
      onTap: () => context.go('/package/${package.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Photography header (placeholder CDN photos until the admin
          // panel provides the owner's own images).
          SizedBox(
            height: 180,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (package.imageUrl != null)
                  SmartImage(url: package.imageUrl!)
                else ...[
                  const DecoratedBox(
                    decoration:
                        BoxDecoration(gradient: AppColors.inkGradient),
                  ),
                  const GeometricPattern(opacity: 0.07, cell: 72),
                  Center(
                    child: Icon(
                      isUmrah ? Icons.mosque_outlined : Icons.travel_explore,
                      color: AppColors.gold300,
                      size: 52,
                    ),
                  ),
                ],
                // Cinematic scrim for badge/label legibility.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.ink950.withValues(alpha: 0.10),
                        Colors.transparent,
                        AppColors.ink950.withValues(alpha: 0.55),
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
                // `highlight`, not `package.featured`.
                //
                // The homepage carousel is fed by featuredPackagesProvider,
                // which selects on exactly that flag — so every card in
                // "Featured Journeys" carried MOST POPULAR, always, by
                // construction. A badge that is on 100% of the cards in a
                // section is not a badge, and sample_data.dart already says
                // so: "a badge on every card communicates nothing and reads
                // as fake." The intent was right; it was wired to the field
                // that chooses the list rather than to a decision about one
                // item in it.
                //
                // Now the caller nominates the lead — which on the homepage
                // is index 0, the same card that carries AutoSheen, so the
                // two signals point at the same package instead of
                // disagreeing.
                if (highlight)
                  Positioned(
                    top: AppSpace.md,
                    left: AppSpace.md,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        gradient: AppColors.goldGradient,
                        borderRadius:
                            BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        'MOST POPULAR',
                        style: AppType.eyebrow(color: Colors.white)
                            .copyWith(fontSize: 10, letterSpacing: 1.6),
                      ),
                    ),
                  ),
                Positioned(
                  bottom: AppSpace.md,
                  right: AppSpace.md,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.ink950.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: AppColors.lineOnDark),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.schedule,
                            size: 13, color: AppColors.gold300),
                        const SizedBox(width: 5),
                        Text(
                          package.durationLabel,
                          style: AppType.bodySmall(color: Colors.white)
                              .copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                // The frosted price chip that used to sit here is gone.
                // The card already prints the price at its foot, under
                // "FROM" — the qualified, honest version — so the chip
                // was the same number twice, forty pixels apart, with the
                // more prominent placement given to the less accurate
                // framing. The duration chip stays: that is information
                // the foot of the card does not repeat.
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(package.title,
                    style: AppType.h3(color: AppColors.textPrimary)),
                const SizedBox(height: 6),
                Text(
                  package.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(),
                ),
                const SizedBox(height: AppSpace.sm + 4),
                // The details buyers actually compare: what's included
                // and (for Umrah) which hotels — right on the card.
                for (final inc in package.inclusions.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(Icons.check_circle,
                              size: 13, color: AppColors.gold600),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(inc,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall(
                                      color: AppColors.textSecondary)
                                  .copyWith(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                if (package.inclusions.length > 3)
                  Padding(
                    padding: const EdgeInsets.only(left: 20, bottom: 2),
                    child: Text(
                        ltr('+ ${package.inclusions.length - 3} more '
                            'included'),
                        style: AppType.bodySmall(
                                color: AppColors.gold700)
                            .copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700)),
                  ),
                if (package.makkahHotel != null ||
                    package.madinahHotel != null) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (package.makkahHotel != null)
                        _HotelChip(
                            city: 'Makkah',
                            name: package.makkahHotel!),
                      if (package.madinahHotel != null)
                        _HotelChip(
                            city: 'Madinah',
                            name: package.madinahHotel!),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpace.sm + 4),
                const Divider(),
                const SizedBox(height: AppSpace.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(L.t(lang, 'common.from'),
                            style: AppType.eyebrow(
                                    color: AppColors.textTertiary)
                                .copyWith(
                                    fontSize: 10, letterSpacing: 1.8)),
                        const SizedBox(height: 2),
                        PriceText(amount: package.pricePkr, size: 24),
                      ],
                    ),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.gold500),
                      ),
                      child: const Icon(Icons.arrow_forward,
                          size: 18, color: AppColors.gold600),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
        ),
        // Opposite the "MOST POPULAR" flag so the two never collide on a
        // featured card.
        Positioned(
          top: AppSpace.md,
          right: AppSpace.md,
          child: ShortlistButton(package: package),
        ),
      ],
    );
  }
}

/// Compact "city · hotel" chip on package cards.
class _HotelChip extends StatelessWidget {
  const _HotelChip({required this.city, required this.name});

  final String city;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.ink100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.hotel_outlined,
              size: 12, color: AppColors.ink600),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text('$city · $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: AppColors.ink700)
                    .copyWith(
                        fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

/// Pulsing placeholder grid shown while packages stream in.
///
/// reduced-motion-exempt: this loop is opacity only — nothing moves, and
/// nothing changes size or position. It is a loading indicator that
/// exists for a second or two and then is gone. prefers-reduced-motion
/// asks for less MOVEMENT; freezing the one thing on screen whose job is
/// to say "still working" would make the wait read as a hang.
class PackageGridSkeleton extends StatefulWidget {
  const PackageGridSkeleton({super.key, this.count = 3});

  final int count;

  @override
  State<PackageGridSkeleton> createState() => _PackageGridSkeletonState();
}

class _PackageGridSkeletonState extends State<PackageGridSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 1024
          ? 3
          : constraints.maxWidth >= 680
              ? 2
              : 1;
      final width =
          ((constraints.maxWidth - (columns - 1) * AppSpace.lg) / columns)
              .clamp(0.0, double.infinity);
      return FadeTransition(
        opacity: Tween(begin: 0.55, end: 1.0).animate(_pulse),
        child: Wrap(
          spacing: AppSpace.lg,
          runSpacing: AppSpace.lg,
          children: [
            for (var i = 0; i < widget.count; i++)
              Container(
                width: width,
                height: 360,
                decoration: BoxDecoration(
                  color: AppColors.mist,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
          ],
        ),
      );
    });
  }
}

/// Responsive grid of package cards.
class PackageGrid extends StatelessWidget {
  const PackageGrid({super.key, required this.packages});

  final List<TravelPackage> packages;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1024
            ? 3
            : constraints.maxWidth >= 680
                ? 2
                : 1;
        return Wrap(
          spacing: AppSpace.lg,
          runSpacing: AppSpace.lg,
          children: [
            for (final p in packages)
              SizedBox(
                width: ((constraints.maxWidth -
                            (columns - 1) * AppSpace.lg) /
                        columns)
                    .clamp(0.0, double.infinity),
                child: PackageCard(package: p),
              ),
          ],
        );
      },
    );
  }
}
