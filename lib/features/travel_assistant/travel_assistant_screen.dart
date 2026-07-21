import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';

class TravelAssistantScreen extends StatelessWidget {
  const TravelAssistantScreen({super.key});

  static const _services = [
    (
      Icons.flight_takeoff,
      'Before You Fly',
      'Flight reminders, document checklists, packing guidance and airport procedures.'
    ),
    (
      Icons.explore_outlined,
      'During Your Trip',
      'On-ground support, hotel issues, transport coordination and emergency help.'
    ),
    (
      Icons.home_outlined,
      'After You Return',
      'Feedback, lost item follow-ups and planning your next journey.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          title: 'Travel Assistant',
          subtitle: 'A real human by your side — 24/7, on WhatsApp',
          imageUrl: BrandImages.bannerWing,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Column(
            children: [
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900 ? 3 : 1;
                final width =
                    ((constraints.maxWidth - (columns - 1) * 20) / columns)
                        .clamp(0.0, double.infinity);
                return Wrap(
                  spacing: 20,
                  runSpacing: 20,
                  children: [
                    for (final (icon, title, text) in _services)
                      SizedBox(
                        width: width,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(icon,
                                    color: BrandColors.gold, size: 40),
                                const SizedBox(height: 16),
                                Text(title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 17,
                                        color: BrandColors.navy)),
                                const SizedBox(height: 8),
                                Text(text,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        color: BrandColors.textMuted,
                                        height: 1.5)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(height: 36),
              FilledButton.icon(
                onPressed: () => openWhatsApp(
                    message:
                        'Assalam o Alaikum! I need help from the travel assistant.'),
                style: FilledButton.styleFrom(
                    backgroundColor: BrandColors.whatsappGreen),
                icon: const Icon(Icons.chat),
                label: Text(
                    'Chat with us — ${AppConstants.whatsappDisplay}'),
              ),
              const SizedBox(height: 48),
              // Corporate travel desk (owner-site content): payment
              // models and a dedicated corporate CTA.
              const _CorporateDesk(),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}

/// Corporate travel assistant: the two payment models offered to
/// business clients, ported from the owner's original site.
class _CorporateDesk extends StatelessWidget {
  const _CorporateDesk();

  static const _models = [
    (
      Icons.payments_outlined,
      'Cash Base / Advance Payment',
      'Payment made in advance before booking confirmation. Best for '
          'one-time bookings, urgent travel needs and smooth, '
          'hassle-free processing.'
    ),
    (
      Icons.credit_score_outlined,
      'Credit Base Facility',
      'Approved corporate clients avail an approximate PKR 2,000,000 '
          'credit limit with payment due 15 days from invoice or '
          'booking date.'
    ),
    (
      Icons.support_agent_outlined,
      'Dedicated Account Management',
      'For companies with frequent travel: dedicated invoicing, '
          'account management and better internal cash-flow support.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: AppColors.inkGradient,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
            color: AppColors.gold400.withValues(alpha: 0.35)),
        boxShadow: AppShadows.rest,
      ),
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CORPORATE TRAVEL DESK',
              style: AppType.eyebrow(color: AppColors.gold300)
                  .copyWith(letterSpacing: 2.2)),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Looking for a Reliable Corporate Travel Assistant?',
              style:
                  AppType.h2(color: Colors.white).copyWith(fontSize: 24)),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Visas, tickets, hotels and transport for your business '
              'journeys — planned, confirmed and invoiced '
              'professionally.',
              style: AppType.body(color: AppColors.textOnDarkMuted)),
          const SizedBox(height: AppSpace.lg),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 860 ? 3 : 1;
            final width =
                ((constraints.maxWidth - (columns - 1) * AppSpace.md) /
                        columns)
                    .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.md,
              children: [
                for (final (icon, title, text) in _models)
                  SizedBox(
                    width: width,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpace.md + 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.07),
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon,
                              size: 24, color: AppColors.gold300),
                          const SizedBox(height: AppSpace.sm + 2),
                          Text(title,
                              style: AppType.h3(color: Colors.white)
                                  .copyWith(fontSize: 15.5)),
                          const SizedBox(height: 6),
                          Text(text,
                              style: AppType.bodySmall(
                                  color: AppColors.textOnDarkMuted)),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: AppSpace.lg),
          FilledButton.icon(
            onPressed: () => openWhatsApp(
                message: 'Assalam o Alaikum! I need a corporate travel '
                    'plan for my company (visas, tickets, hotels, '
                    'transport).'),
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold500,
                foregroundColor: Colors.white),
            icon: const Icon(Icons.business_center_outlined, size: 18),
            label: const Text('Get a Custom Corporate Plan'),
          ),
        ],
      ),
    );
  }
}
