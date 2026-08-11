/// The Saudi Airline Promo 2026 entry point on the landing page.
///
/// One card, one destination: the promo page, where the request is
/// actually made. It carries no price — a promotional fare moves weekly,
/// and a figure printed on the home page is a figure the desk has to
/// honour to a customer who read it a month ago.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/gold_button.dart';

class SaudiaPromoStrip extends StatelessWidget {
  const SaudiaPromoStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 720;
      final copy = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.gold500.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border:
                  Border.all(color: AppColors.gold500.withValues(alpha: 0.5)),
            ),
            child: Text('PROMOTION · 2026',
                style: AppType.eyebrow(color: AppColors.gold700)
                    .copyWith(fontSize: 10, letterSpacing: 1.6)),
          ),
          const SizedBox(height: 12),
          Text('Saudi Airline Promo 2026',
              style: AppType.h2(color: Colors.white).copyWith(fontSize: 26)),
          const SizedBox(height: 8),
          Text(
            'Saudia fares to Jeddah, Madinah and Riyadh. Send us your '
            'dates and our ticketing desk confirms the best available '
            'fare on WhatsApp — no payment to ask.',
            style: AppType.body(color: AppColors.textOnDarkMuted)
                .copyWith(fontSize: 14, height: 1.55),
          ),
        ],
      );
      final cta = GoldButton(
        label: 'Request Saudia Fare',
        icon: Icons.flight_takeoff_rounded,
        onPressed: () => context.go('/saudi-airline-promo-2026'),
      );

      return Container(
        padding: EdgeInsets.all(narrow ? AppSpace.lg : AppSpace.xl),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF06251C), Color(0xFF0B3D2E), Color(0xFF07283A)],
          ),
          border: Border.all(color: AppColors.gold500.withValues(alpha: 0.28)),
          boxShadow: AppShadows.rest,
        ),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [copy, const SizedBox(height: AppSpace.md), cta],
              )
            : Row(
                children: [
                  Expanded(child: copy),
                  const SizedBox(width: AppSpace.lg),
                  cta,
                ],
              ),
      );
    });
  }
}
