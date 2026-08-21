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
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}
