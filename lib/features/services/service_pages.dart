import 'package:flutter/material.dart';

import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/package_card.dart' show PriceText;
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../../data/content/services_data.dart';
import '../flights/flight_inquiry_section.dart';
import '../hotels/hotel_request.dart';
import '../procurement/service_request.dart';

/// ── Hotels ───────────────────────────────────────────────────────────────
class HotelsScreen extends StatelessWidget {
  const HotelsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final makkah =
        hotelRates.where((h) => h.city == 'Makkah').toList(growable: false);
    final madinah =
        hotelRates.where((h) => h.city == 'Madinah').toList(growable: false);
    return Column(
      children: [
        const PageHeader(
          eyebrow: 'Hotel reservations',
          title: 'Makkah & Madinah Hotels',
          subtitle: 'From budget-smart towers to Haram-view five-stars — '
              'booked at trade rates, confirmed in writing',
          imageUrl: BrandImages.bannerMosqueDomes,
        ),
        const SizedBox(height: 48),
        // Procurement workflow: request → vendor network → best offer.
        // (The "compare live hotel prices" strip that used to follow it
        // only deep-linked to Booking.com and Agoda — removed on the
        // owner's directive against fake functionality: this page's job
        // is the request form, not sending visitors to competitors.)
        const Reveal(child: HotelRequestSection()),
        const SizedBox(height: 40),
        const Reveal(child: HotelRequestTracker()),
        const SizedBox(height: 48),
        // Admin-published hotel profiles (appears once the team adds
        // hotels in the Procurement Desk).
        const Reveal(child: HotelDirectorySection()),
        const SizedBox(height: 48),
        // Comfort levels + room types explainer (owner site content).
        const Reveal(child: _ComfortAndRooms()),
        const SizedBox(height: 48),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Reveal(child: _CityRates(city: 'Makkah', rates: makkah)),
              const SizedBox(height: AppSpace.xl),
              Reveal(child: _CityRates(city: 'Madinah', rates: madinah)),
              const SizedBox(height: AppSpace.xl),
              const _RateDisclaimer(
                  service: 'hotel',
                  message:
                      'Per-room per-night, quad occupancy base, subject to '
                      'season and availability. Ramadan and Hajj-season '
                      'rates differ significantly.'),
            ],
          ),
        ),
        const SizedBox(height: 64),
      ],
    );
  }
}

class _CityRates extends StatelessWidget {
  const _CityRates({required this.city, required this.rates});
  final String city;
  final List<HotelRate> rates;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$city hotels', style: AppType.h2()),
        const SizedBox(height: AppSpace.lg),
        LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 1024
              ? 4
              : constraints.maxWidth >= 680
                  ? 2
                  : 1;
          final width =
              ((constraints.maxWidth - (columns - 1) * AppSpace.md) /
                      columns)
                  .clamp(0.0, double.infinity);
          return Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.md,
            children: [
              for (final h in rates)
                SizedBox(
                  width: width,
                  child: HoverLift(
                    goldBorderOnHover: true,
                    onTap: () => openWhatsApp(
                        message:
                            'Assalam o Alaikum! Please quote ${h.name}, '
                            '$city for my dates.'),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: h.category == '5-Star'
                                  ? AppColors.gold100
                                  : AppColors.mist,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(h.category.toUpperCase(),
                                style: AppType.eyebrow(
                                        color: h.category == '5-Star'
                                            ? AppColors.gold700
                                            : AppColors.ink500)
                                    .copyWith(
                                        fontSize: 9,
                                        letterSpacing: 1.4)),
                          ),
                          const SizedBox(height: AppSpace.md),
                          Text(h.name,
                              style:
                                  AppType.h3().copyWith(fontSize: 16)),
                          const SizedBox(height: 4),
                          Row(children: [
                            const Icon(Icons.place_outlined,
                                size: 14, color: AppColors.gold600),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(h.distance,
                                  style: AppType.bodySmall()
                                      .copyWith(fontSize: 12)),
                            ),
                          ]),
                          const Divider(height: AppSpace.lg * 2),
                          Text('PER NIGHT FROM',
                              style: AppType.eyebrow(
                                      color: AppColors.textTertiary)
                                  .copyWith(
                                      fontSize: 9, letterSpacing: 1.6)),
                          const SizedBox(height: 2),
                          PriceText(amount: h.perNightPkr, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        }),
      ],
    );
  }
}

/// ── Air tickets ──────────────────────────────────────────────────────────
class FlightsScreen extends StatelessWidget {
  const FlightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          eyebrow: 'Air ticketing',
          title: 'Air Tickets',
          subtitle: 'Umrah routes, Gulf, Europe and beyond — group fares '
              'and flexible dates through IATA partners',
          imageUrl: BrandImages.bannerWing,
        ),
        const SizedBox(height: 48),
        // ONE ticket request form on this page.
        //
        // There were two, stacked: this "Find Your Perfect Flights" form
        // and a second, thinner one above it. Two forms asking for the
        // same thing on one page is a coin toss for the customer, and
        // only one of them fed the Procurement Desk. The remaining one
        // does — see FlightInquirySection._submit.
        const ContentContainer(
            child: Reveal(child: FlightInquirySection())),
        const SizedBox(height: 40),
        const Reveal(child: HotelRequestTracker()),
        const SizedBox(height: 48),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Reveal(
                child: LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1024
                      ? 3
                      : constraints.maxWidth >= 680
                          ? 2
                          : 1;
                  final width = ((constraints.maxWidth -
                              (columns - 1) * AppSpace.md) /
                          columns)
                      .clamp(0.0, double.infinity);
                  return Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.md,
                    children: [
                      for (final r in flightRoutes)
                        SizedBox(
                          width: width,
                          child: _RouteCard(route: r),
                        ),
                    ],
                  );
                }),
              ),
              const SizedBox(height: AppSpace.xl),
              const _RateDisclaimer(
                  service: 'ticket',
                  message:
                      'Return economy fares including taxes, moving with '
                      'airline inventory. Group and Umrah block seats often '
                      'beat these rates — always ask.'),
            ],
          ),
        ),
        const SizedBox(height: 64),
      ],
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.route});
  final FlightRoute route;

  @override
  Widget build(BuildContext context) {
    return HoverLift(
      goldBorderOnHover: true,
      onTap: () => openWhatsApp(
          message: 'Assalam o Alaikum! Please quote '
              '${route.from} › ${route.to} for my dates.'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(route.from,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                AppType.h3().copyWith(fontSize: 16)),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(Icons.flight_takeoff,
                            size: 18, color: AppColors.gold600),
                      ),
                      Flexible(
                        child: Text(route.to,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                AppType.h3().copyWith(fontSize: 16)),
                      ),
                    ],
                  ),
                ),
                if (route.tag != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      gradient: AppColors.goldGradient,
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(route.tag!,
                        style: AppType.eyebrow(color: Colors.white)
                            .copyWith(
                                fontSize: 8.5, letterSpacing: 1.2)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(route.airlineHint,
                style: AppType.bodySmall().copyWith(fontSize: 12)),
            const Divider(height: AppSpace.lg * 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('RETURN FROM',
                        style: AppType.eyebrow(
                                color: AppColors.textTertiary)
                            .copyWith(fontSize: 9, letterSpacing: 1.6)),
                    const SizedBox(height: 2),
                    PriceText(amount: route.fromPkr, size: 20),
                  ],
                ),
                const Spacer(),
                const Icon(Icons.arrow_forward,
                    size: 18, color: AppColors.gold600),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// ── Ground transport ─────────────────────────────────────────────────────
class TransportScreen extends StatelessWidget {
  const TransportScreen({super.key});

  static const _icons = {
    'car': Icons.directions_car_outlined,
    'suv': Icons.airport_shuttle_outlined,
    'van': Icons.airport_shuttle,
    'bus': Icons.directions_bus_outlined,
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          eyebrow: 'Ground transport',
          title: 'Saudi Arabia Transport',
          subtitle: 'Airport transfers, intercity travel and Ziyarat '
              'fleets — clean vehicles, vetted drivers, fixed rates',
          imageUrl: BrandImages.bannerSheikhZayed,
        ),
        const SizedBox(height: 48),
        // Vendor-network transfer procurement + request tracking.
        const Reveal(child: ServiceRequestSection(service: 'transport')),
        const SizedBox(height: 40),
        const Reveal(child: HotelRequestTracker()),
        const SizedBox(height: 48),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Reveal(
                child: LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1024
                      ? 3
                      : constraints.maxWidth >= 680
                          ? 2
                          : 1;
                  final width = ((constraints.maxWidth -
                              (columns - 1) * AppSpace.md) /
                          columns)
                      .clamp(0.0, double.infinity);
                  return Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.md,
                    children: [
                      for (final t in transportOptions)
                        SizedBox(
                          width: width,
                          child: HoverLift(
                            goldBorderOnHover: true,
                            onTap: () => openWhatsApp(
                                message:
                                    'Assalam o Alaikum! Please quote '
                                    '${t.vehicle} for: ${t.route}.'),
                            child: Padding(
                              padding:
                                  const EdgeInsets.all(AppSpace.lg),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Container(
                                      padding:
                                          const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        gradient:
                                            AppColors.inkGradient,
                                        borderRadius:
                                            BorderRadius.circular(
                                                AppRadius.sm),
                                      ),
                                      child: Icon(
                                          _icons[t.icon] ??
                                              Icons
                                                  .directions_car_outlined,
                                          color: AppColors.gold300,
                                          size: 22),
                                    ),
                                    const SizedBox(
                                        width: AppSpace.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(t.vehicle,
                                              style: AppType.h3()
                                                  .copyWith(
                                                      fontSize: 15)),
                                          Text('${t.capacity} guests',
                                              style: AppType
                                                      .bodySmall()
                                                  .copyWith(
                                                      fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                  ]),
                                  const SizedBox(height: AppSpace.md),
                                  Text(t.route,
                                      style: AppType.bodySmall()),
                                  const Divider(
                                      height: AppSpace.lg * 2),
                                  Row(children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('FROM',
                                            style: AppType.eyebrow(
                                                    color: AppColors
                                                        .textTertiary)
                                                .copyWith(
                                                    fontSize: 9,
                                                    letterSpacing:
                                                        1.6)),
                                        const SizedBox(height: 2),
                                        PriceText(
                                            amount: t.fromPkr,
                                            size: 20),
                                      ],
                                    ),
                                    const Spacer(),
                                    const Icon(Icons.arrow_forward,
                                        size: 18,
                                        color: AppColors.gold600),
                                  ]),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                }),
              ),
              const SizedBox(height: AppSpace.xl),
              const _RateDisclaimer(
                  service: 'transport',
                  message:
                      'Per-vehicle rates in PKR equivalent, settled in SAR '
                      'locally if preferred. Includes driver and fuel; '
                      'season may apply.'),
            ],
          ),
        ),
        const SizedBox(height: 64),
      ],
    );
  }
}

/// Shared disclaimer + CTA band under every rates grid.
class _RateDisclaimer extends StatelessWidget {
  const _RateDisclaimer({required this.service, required this.message});
  final String service;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        gradient: AppColors.inkGradient,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Flex(
        direction:
            context.isMobile ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: context.isMobile
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: context.isMobile ? 0 : 1,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline,
                    color: AppColors.gold300, size: 20),
                const SizedBox(width: AppSpace.sm + 2),
                Expanded(
                  child: Text(message,
                      style: AppType.bodySmall(
                          color: AppColors.textOnDarkMuted)),
                ),
              ],
            ),
          ),
          SizedBox(
              width: context.isMobile ? 0 : AppSpace.lg,
              height: context.isMobile ? AppSpace.md : 0),
          GoldButton(
            label: 'Get Today\'s Exact Rate',
            icon: Icons.chat,
            onPressed: () => openWhatsApp(
                message:
                    'Assalam o Alaikum! Please share today\'s $service '
                    'rates.'),
          ),
        ],
      ),
    );
  }
}

/// Comfort levels and room-type explainer — ported from the owner's
/// original site so guests understand exactly what they're choosing
/// before they request availability.
class _ComfortAndRooms extends StatelessWidget {
  const _ComfortAndRooms();

  static const _tiers = [
    (
      'Economy',
      '3-Star · Smart Choice',
      [
        'Most affordable pricing',
        '500m–1200m from Haram',
        'Free shuttle service',
        'High-speed WiFi included',
      ],
      false,
    ),
    (
      'Standard',
      '4-Star · Best Value',
      [
        'Superior comfort & design',
        '300m–700m walking distance',
        'Family-friendly suites',
        'On-site dining & lounge',
      ],
      true,
    ),
    (
      'VIP Luxury',
      '5-Star · Elite Experience',
      [
        'Haram-view access, steps away',
        'Priority for elderly & families',
        '24/7 VIP concierge',
        'Luxury shuttle & housekeeping',
      ],
      false,
    ),
  ];

  static const _rooms = [
    ('Sharing', 'Multi-guest · Solo',
        'A clean, thoughtfully shared space for solo travelers — the '
            'most affordable way to stay near the Haram.'),
    ('Quad', '4 Persons · Private',
        'Spacious private room for four. Ideal for groups seeking both '
            'value and comfort.'),
    ('Triple', '3 Persons · Private',
        'Perfect for small families or close friends — extra space and '
            'premium bedding.'),
    ('Double', '2 Persons · Private',
        'Our best-seller: elegant privacy for couples or companions.'),
  ];

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CHOOSE YOUR COMFORT LEVEL',
              style: AppType.eyebrow(color: AppColors.gold600)),
          const SizedBox(height: AppSpace.sm),
          Text('From Budget-Smart to Haram View',
              style: AppType.h2()),
          const SizedBox(height: AppSpace.sm),
          Text(
              'From budget-friendly hotels to premium luxury — select '
              'the perfect stay for your spiritual journey in Makkah '
              'and Madinah.',
              style: AppType.body(color: AppColors.textSecondary)),
          const SizedBox(height: AppSpace.lg),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 3
                : constraints.maxWidth >= 620
                    ? 2
                    : 1;
            final width = ((constraints.maxWidth -
                        (columns - 1) * AppSpace.lg) /
                    columns)
                .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                for (final (name, tag, points, popular) in _tiers)
                  SizedBox(
                    width: width,
                    child: HoverLift(
                      goldBorderOnHover: true,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                    child:
                                        Text(name, style: AppType.h3())),
                                if (popular)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      gradient: AppColors.goldGradient,
                                      borderRadius: BorderRadius.circular(
                                          AppRadius.pill),
                                    ),
                                    child: Text('MOST REQUESTED',
                                        style: AppType.eyebrow(
                                                color: Colors.white)
                                            .copyWith(
                                                fontSize: 9,
                                                letterSpacing: 1.4)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(tag,
                                style: AppType.bodySmall(
                                    color: AppColors.gold600)),
                            const SizedBox(height: AppSpace.md),
                            for (final p in points)
                              Padding(
                                padding:
                                    const EdgeInsets.only(bottom: 7),
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.check_circle,
                                        size: 15,
                                        color: AppColors.success),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(p,
                                            style: AppType.bodySmall(
                                                color: AppColors
                                                    .textSecondary))),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: AppSpace.xl + 8),
          Text('ROOM TYPES EXPLAINED',
              style: AppType.eyebrow(color: AppColors.gold600)),
          const SizedBox(height: AppSpace.sm),
          Text('Sharing, Quad, Triple & Double', style: AppType.h2()),
          const SizedBox(height: AppSpace.lg),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 620
                    ? 2
                    : 1;
            final width = ((constraints.maxWidth -
                        (columns - 1) * AppSpace.md) /
                    columns)
                .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.md,
              children: [
                for (final (name, tag, body) in _rooms)
                  SizedBox(
                    width: width,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpace.md + 4),
                      decoration: BoxDecoration(
                        color: AppColors.ink50,
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: AppColors.ink200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              style:
                                  AppType.h3().copyWith(fontSize: 16)),
                          const SizedBox(height: 2),
                          Text(tag,
                              style: AppType.bodySmall(
                                      color: AppColors.gold600)
                                  .copyWith(fontSize: 12)),
                          const SizedBox(height: AppSpace.sm),
                          Text(body,
                              style: AppType.bodySmall(
                                  color: AppColors.textSecondary)),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}
