import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/depth_3d.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../data/content/city_data.dart';
import '../../data/content/services_data.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Umrah cost estimator.
///
/// The site already had a five-step customiser that collected travellers,
/// nights, hotel tier and departure city — and then computed nothing. The
/// visitor filled in a whole form and never saw a number, which is the
/// worst version of a pricing page: it asks for effort and returns none.
///
/// It is anchored on the PACKAGES the company actually sells, adjusted
/// by its published rate card for extra nights and departure city. See
/// _tierPackage below for why that distinction was the whole exercise:
/// the first cut summed the rate card and came out a third under the
/// company's own published prices.
///
/// It shows a RANGE, not a figure. A single number reads as a quote, and
/// a quote is something the desk issues after checking live availability
/// — not something a calculator issues before.
/// ─────────────────────────────────────────────────────────────────────────

/// Hotel category as published in the rate card.
enum HotelTier {
  economy('Economy', 'Economy', '~900m walk'),
  premium('Premium', 'Premium', '~250–450m'),
  fiveStar('5-Star', 'Five-star', 'Haram-facing');

  const HotelTier(this.rateKey, this.label, this.note);

  /// Must match HotelRate.category strings exactly.
  final String rateKey;
  final String label;
  final String note;
}

/// Packages already carry the company's margin, so the band above the
/// base covers date and occupancy variation rather than a rebuild of
/// the price.
const _rangeTop = 1.25;

/// Which published package each hotel tier corresponds to.
///
/// THIS IS THE CORRECTION THAT MATTERS. The first version of this
/// estimator summed the rate card in services_data.dart — visa, airfare,
/// per-night hotel, transfers — and produced PKR 265,500 per person for
/// nine nights. The site's own Executive package is PKR 425,000 for nine
/// nights.
///
/// The rate card is a list of component floors. It contains no guided
/// Ziyarat, no meals, no travel assistant, no group handling and no
/// margin, so summing it undercuts the company's real prices by roughly
/// a third. An estimator that quotes a third under the published package
/// helps nobody: the desk cannot honour it, and the customer arrives
/// believing they were quoted one thing and sold another.
///
/// So the estimate is anchored on the products actually sold, and the
/// rate card supplies only the DELTA — nights beyond the package length,
/// and the fare difference between departure cities.
const _tierPackage = <HotelTier, ({String title, int price, int nights})>{
  HotelTier.economy:
      (title: 'Economy Umrah Package', price: 285000, nights: 14),
  HotelTier.premium:
      (title: 'Executive Umrah Package', price: 425000, nights: 9),
  HotelTier.fiveStar:
      (title: 'VIP Umrah Package', price: 695000, nights: 7),
};

class UmrahEstimate {
  const UmrahEstimate({
    required this.basePackage,
    required this.baseNights,
    required this.basePrice,
    required this.extraNights,
    required this.extraNightsCost,
    required this.departureAdjustment,
    required this.travellers,
    required this.departureKnown,
  });

  final String basePackage;
  final int baseNights;
  final int basePrice;

  /// Nights requested beyond the package length, and what the published
  /// per-night rate adds for them.
  final int extraNights;
  final int extraNightsCost;

  /// Difference between this departure city's published fare and the
  /// Lahore fare the packages are quoted against. Negative for Karachi,
  /// which is cheaper to Jeddah on the published card.
  final int departureAdjustment;

  final int travellers;
  final bool departureKnown;

  int get perPerson => basePrice + extraNightsCost + departureAdjustment;
  int get totalLow => perPerson * travellers;
  int get totalHigh => (totalLow * _rangeTop).round();
}

/// Rooms are shared two to a room — the basis every package on this site
/// is quoted on — so a lone traveller carries the whole room.
int _roomsFor(int travellers) => (travellers / 2).ceil();

UmrahEstimate estimateUmrah({
  required String departureSlug,
  required int travellers,
  required int makkahNights,
  required int madinahNights,
  required HotelTier tier,
}) {
  final pkg = _tierPackage[tier]!;
  final requested = makkahNights + madinahNights;
  final extra = requested > pkg.nights ? requested - pkg.nights : 0;

  int nightlyRate(String city) {
    final matches = hotelRates
        .where((h) => h.city == city && h.category == tier.rateKey)
        .toList();
    if (matches.isEmpty) return 0;
    return matches.map((h) => h.perNightPkr).reduce((a, b) => a < b ? a : b);
  }

  final rooms = _roomsFor(travellers);
  final share = rooms / travellers;

  // Extra nights are assumed in Makkah — that is where pilgrims extend.
  // A SHORTER trip does not discount below the package price: a package
  // is sold as a unit, and pretending otherwise would be the same error
  // in the other direction.
  final extraCost = (nightlyRate('Makkah') * extra * share).round();

  final city = cityBySlug(departureSlug);
  final hubName = city == null
      ? null
      : (city.departsLocally
          ? city.name
          : cities
              .where((c) =>
                  c.airportCode == city.nearestHubCode && c.departsLocally)
              .map((c) => c.name)
              .firstOrNull);

  int fareFrom(String? from) {
    if (from == null) return 0;
    final f = flightRoutes.where((r) => r.to == 'Jeddah' && r.from == from);
    return f.isEmpty
        ? 0
        : f.map((r) => r.fromPkr).reduce((a, b) => a < b ? a : b);
  }

  final baseFare = fareFrom('Lahore');
  final thisFare = fareFrom(hubName);
  final known = thisFare > 0 && baseFare > 0;

  return UmrahEstimate(
    basePackage: pkg.title,
    baseNights: pkg.nights,
    basePrice: pkg.price,
    extraNights: extra,
    extraNightsCost: extraCost,
    departureAdjustment: known ? thisFare - baseFare : 0,
    departureKnown: known,
    travellers: travellers,
  );
}

String formatPkrShort(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class UmrahEstimatorSection extends ConsumerStatefulWidget {
  const UmrahEstimatorSection({super.key});

  @override
  ConsumerState<UmrahEstimatorSection> createState() =>
      _UmrahEstimatorSectionState();
}

class _UmrahEstimatorSectionState
    extends ConsumerState<UmrahEstimatorSection> {
  String _city = 'lahore';
  int _travellers = 2;
  int _makkah = 5;
  int _madinah = 4;
  HotelTier _tier = HotelTier.premium;

  UmrahEstimate get _e => estimateUmrah(
        departureSlug: _city,
        travellers: _travellers,
        makkahNights: _makkah,
        madinahNights: _madinah,
        tier: _tier,
      );

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    final e = _e;

    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            eyebrow: 'Estimate',
            title: 'What will your Umrah actually cost?',
            subtitle:
                'Built on the packages we actually sell, adjusted by our '
                'published rates for extra nights and your departure city. '
                'Move the numbers and watch it change.',
          ),
          const SizedBox(height: AppSpace.xl),
          Flex(
            direction: mobile ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: mobile ? 0 : 5, child: _controls()),
              SizedBox(
                  width: mobile ? 0 : AppSpace.xl,
                  height: mobile ? AppSpace.lg : 0),
              Expanded(flex: mobile ? 0 : 4, child: _result(e)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _controls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('DEPARTING FROM'),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final c in cities.take(6))
              _Chip(
                label: '${c.name} (${c.airportCode})',
                selected: _city == c.slug,
                onTap: () => setState(() => _city = c.slug),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        _label('HOTEL STANDARD'),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final t in HotelTier.values)
              _Chip(
                label: '${t.label} · ${t.note}',
                selected: _tier == t,
                onTap: () => setState(() => _tier = t),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        _Stepper(
          label: 'Travellers',
          value: _travellers,
          min: 1,
          max: 12,
          hint: _travellers == 1
              ? 'Single occupancy — you pay for the whole room'
              : '${_roomsFor(_travellers)} room(s), twin sharing',
          onChanged: (v) => setState(() => _travellers = v),
        ),
        _Stepper(
          label: 'Nights in Makkah',
          value: _makkah,
          min: 1,
          max: 30,
          onChanged: (v) => setState(() => _makkah = v),
        ),
        _Stepper(
          label: 'Nights in Madinah',
          value: _madinah,
          min: 0,
          max: 30,
          onChanged: (v) => setState(() => _madinah = v),
        ),
      ],
    );
  }

  Widget _label(String s) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.sm + 2),
        child: Text(s,
            style: AppType.eyebrow(color: AppColors.gold600)
                .copyWith(fontSize: 10.5, letterSpacing: 1.8)),
      );

  Widget _result(UmrahEstimate e) {
    final rows = <(String, int, String?)>[
      (
        e.basePackage,
        e.basePrice,
        '${e.baseNights} nights · visa, flights, hotels, transfers & Ziyarat'
      ),
      if (e.extraNights > 0)
        (
          '+ ${e.extraNights} extra night${e.extraNights == 1 ? '' : 's'}',
          e.extraNightsCost,
          'Makkah, ${_tier.label.toLowerCase()}, twin sharing'
        ),
      if (e.departureAdjustment != 0)
        (
          e.departureAdjustment > 0
              ? 'Departure from ${cityBySlug(_city)?.name}'
              : 'Departure saving from ${cityBySlug(_city)?.name}',
          e.departureAdjustment,
          'vs the Lahore fare packages are quoted against'
        ),
    ];

    return Tilt3D(
      maxTilt: 0.02,
      child: Container(
        decoration: BoxDecoration(
          gradient: AppColors.inkGradient,
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ESTIMATED RANGE',
                style: AppType.eyebrow(color: AppColors.gold300)),
            const SizedBox(height: AppSpace.sm),
            Text(
              'PKR ${formatPkrShort(e.totalLow)} – ${formatPkrShort(e.totalHigh)}',
              style: AppType.h2(color: Colors.white).copyWith(
                  fontSize: 27, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            const SizedBox(height: 4),
            Text(
              '$_travellers traveller${_travellers == 1 ? '' : 's'} · '
              'PKR ${formatPkrShort(e.perPerson)}+ per person',
              style: AppType.bodySmall(color: AppColors.textOnDarkMuted),
            ),
            if (_makkah + _madinah < e.baseNights)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Shorter than the ${e.baseNights}-night package, which is '
                  'sold as a unit — tell us your dates and we will price a '
                  'custom trip properly.',
                  style: AppType.bodySmall(color: AppColors.gold300)
                      .copyWith(fontSize: 12),
                ),
              ),
            const Divider(height: AppSpace.xl, color: AppColors.lineOnDark),
            for (final (name, amount, note) in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm + 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(name,
                              style:
                                  AppType.bodySmall(color: Colors.white)),
                          if (note != null)
                            Text(note,
                                style: AppType.bodySmall(
                                        color: AppColors.textOnDarkFaint)
                                    .copyWith(fontSize: 11.5)),
                        ],
                      ),
                    ),
                    Text(formatPkrShort(amount),
                        style: AppType.bodySmall(color: Colors.white)
                            .copyWith(
                                fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                  ],
                ),
              ),
            if (!e.departureKnown)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: Text(
                  'We have no published fare from this city yet, so the '
                  'estimate uses the package as quoted rather than guessing '
                  'at a difference. Ask us and we will price it live.',
                  style: AppType.bodySmall(color: AppColors.gold300)
                      .copyWith(fontSize: 12),
                ),
              ),
            const SizedBox(height: AppSpace.sm),
            // The disclaimer is not fine print. Every rate above is a
            // published floor, and a visitor who reads the top of the
            // range as their quote will feel misled later.
            Text(
              'Based on our published package prices, per person on twin '
              'sharing. Ramadan, the last ten nights and school holidays '
              'sit above this range, and a firm quote depends on live '
              'availability for your dates.',
              style: AppType.bodySmall(color: AppColors.textOnDarkFaint)
                  .copyWith(fontSize: 11.5, height: 1.5),
            ),
            const SizedBox(height: AppSpace.lg),
            SizedBox(
              width: double.infinity,
              child: GoldButton(
                label: 'Send this to our desk',
                icon: Icons.chat,
                onPressed: () {
                  Analytics.estimatorSend(_city);
                  openWhatsApp(service: 'umrah', source: 'estimator', message: _message(e));
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The message carries the breakdown, not just the total — so the desk
  /// can see exactly which assumptions produced it and correct the one
  /// that is wrong instead of starting the conversation over.
  String _message(UmrahEstimate e) {
    final city = cityBySlug(_city);
    final b = StringBuffer()
      ..writeln('Assalam o Alaikum! I used the estimator on your website:')
      ..writeln()
      ..writeln('Departing: ${city?.name ?? _city} '
          '(${city?.airportCode ?? ''})')
      ..writeln('Travellers: $_travellers')
      ..writeln('Makkah: $_makkah nights · Madinah: $_madinah nights')
      ..writeln('Hotel standard: ${_tier.label}')
      ..writeln()
      ..writeln('Your site estimated PKR ${formatPkrShort(e.totalLow)} – '
          '${formatPkrShort(e.totalHigh)} in total.')
      ..writeln()
      ..write('Could you confirm what this would actually cost for my '
          'dates?');
    return b.toString();
  }
}

class _Chip extends StatelessWidget {
  const _Chip(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.fast,
            padding:
                const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? AppColors.ink800 : Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                  color: selected ? AppColors.ink800 : AppColors.line),
            ),
            child: Text(
              label,
              style: AppType.bodySmall(
                      color: selected ? Colors.white : AppColors.textPrimary)
                  .copyWith(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.hint,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final String? hint;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, String action, VoidCallback? onTap) => IconButton(
          onPressed: onTap,
          tooltip: '$action ${label.toLowerCase()}',
          icon: Icon(i, size: 17),
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: AppType.bodySmall()
                        .copyWith(fontWeight: FontWeight.w700)),
                if (hint != null)
                  Text(hint!,
                      style: AppType.bodySmall(color: AppColors.textTertiary)
                          .copyWith(fontSize: 12)),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              btn(Icons.remove, 'Remove one',
                  value > min ? () => onChanged(value - 1) : null),
              Semantics(
                label: '$value ${label.toLowerCase()}',
                excludeSemantics: true,
                child: SizedBox(
                  width: 30,
                  child: Text('$value',
                      textAlign: TextAlign.center,
                      style: AppType.h3().copyWith(fontSize: 15)),
                ),
              ),
              btn(Icons.add, 'Add one',
                  value < max ? () => onChanged(value + 1) : null),
            ]),
          ),
        ],
      ),
    );
  }
}
