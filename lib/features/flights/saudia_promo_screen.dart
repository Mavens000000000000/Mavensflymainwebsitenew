/// Saudi Airline Promo 2026 — a campaign landing page.
///
/// The same procurement engine as every other request: the form files a
/// numbered request, the fan-out sends it to the suppliers who handle
/// that service, and the desk quotes back. What is different is only
/// what a campaign needs to be different — the carrier is fixed, and the
/// request carries a campaign tag so these enquiries can be told apart
/// on the desk and routed to the supplier who actually holds the fare.
///
/// Deliberately quotes NO price. A promotional fare moves weekly and a
/// number printed here is a number the desk has to honour; the page
/// sells the route and the service, and the rate comes from the desk
/// after a supplier has confirmed it.
library;

import 'package:flutter/material.dart';

import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../hotels/hotel_request.dart' show HotelRequestTracker;
import 'flight_inquiry_section.dart';

/// The tag written onto every request this page files.
const String kSaudiaPromoCampaign = 'Saudi Airline Promo 2026';

/// Must match the name in FlightData.airlines, so the picker, the
/// campaign and the supplier sheet all say the same word.
const String kSaudiaAirline = 'Saudia';

class SaudiaPromoScreen extends StatelessWidget {
  const SaudiaPromoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          eyebrow: 'Promotion · 2026',
          title: 'Saudi Airline Promo 2026',
          subtitle: 'Saudia fares to Jeddah, Madinah and Riyadh — request '
              'your dates and our ticketing desk confirms the best '
              'available fare on WhatsApp',
          imageUrl: BrandImages.bannerWing,
        ),
        const SizedBox(height: 40),
        const ContentContainer(child: Reveal(child: _PromoPoints())),
        const SizedBox(height: 32),
        const ContentContainer(
          child: Reveal(
            child: FlightInquirySection(
              campaign: kSaudiaPromoCampaign,
              lockedAirline: kSaudiaAirline,
              title: 'Saudi Airline Promo 2026 — Request Your Fare',
              subtitle: 'Saudia only. Share your dates and our ticketing '
                  'desk comes back with the confirmed fare, usually '
                  'within 3–4 hours.',
            ),
          ),
        ),
        const SizedBox(height: 40),
        const Reveal(child: HotelRequestTracker()),
        const SizedBox(height: 56),
      ],
    );
  }
}

class _PromoPoints extends StatelessWidget {
  const _PromoPoints();

  static const _points = <(IconData, String, String)>[
    (Icons.flight_takeoff_rounded, 'Saudia direct',
        'Lahore, Karachi and Islamabad to Jeddah, Madinah and Riyadh.'),
    (Icons.luggage_outlined, 'Umrah baggage',
        'Saudia\'s Umrah allowance, confirmed in writing before you pay.'),
    (Icons.groups_2_outlined, 'Groups welcome',
        'Family and jamaat bookings quoted as one request, one number.'),
    (Icons.verified_outlined, 'No payment to request',
        'You get a request number instantly and a fare to approve first.'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth < 620 ? 1 : (c.maxWidth < 940 ? 2 : 4);
      final w = (c.maxWidth - (columns - 1) * AppSpace.md) / columns;
      return Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.md,
        children: [
          for (final (icon, title, body) in _points)
            SizedBox(
              width: w,
              child: Container(
                padding: const EdgeInsets.all(AppSpace.md + 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.ink200),
                  boxShadow: AppShadows.rest,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 24, color: AppColors.gold700),
                    const SizedBox(height: 10),
                    Text(title,
                        style: AppType.h3(color: AppColors.ink900)
                            .copyWith(fontSize: 15)),
                    const SizedBox(height: 5),
                    Text(body, style: AppType.bodySmall()),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}
