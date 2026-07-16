import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';

class UmrahVisaScreen extends StatelessWidget {
  const UmrahVisaScreen({super.key});

  static const _steps = [
    ('Send Documents', 'Share passport copy and photo on WhatsApp.'),
    ('We Process', 'Our team files your Umrah visa application.'),
    ('Visa Issued', 'Receive your e-visa, typically within a few working days.'),
    ('Travel Ready', 'Fly with complete guidance from our travel assistant.'),
  ];

  static const _requirements = [
    'Passport valid for at least 6 months',
    'Recent passport-size photograph (white background)',
    'CNIC copy',
    'For ladies under 45: mahram details (as per current policy)',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          title: 'Umrah Visa Assistance',
          subtitle: 'Fast and reliable Umrah e-visa processing',
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('How it works',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.navy)),
              const SizedBox(height: 20),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900 ? 4 : 2;
                final width =
                    ((constraints.maxWidth - (columns - 1) * 16) / columns)
                        .clamp(0.0, double.infinity);
                return Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final (i, step) in _steps.indexed)
                      SizedBox(
                        width: width,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  backgroundColor: BrandColors.gold,
                                  foregroundColor: BrandColors.navyDark,
                                  child: Text('${i + 1}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                ),
                                const SizedBox(height: 12),
                                Text(step.$1,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: BrandColors.navy)),
                                const SizedBox(height: 6),
                                Text(step.$2,
                                    style: const TextStyle(
                                        color: BrandColors.textMuted,
                                        fontSize: 13,
                                        height: 1.4)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(height: 40),
              const Text('Required documents',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.navy)),
              const SizedBox(height: 16),
              for (final req in _requirements)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle,
                          color: BrandColors.gold, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(req)),
                    ],
                  ),
                ),
              const SizedBox(height: 32),
              Center(
                child: FilledButton.icon(
                  onPressed: () => openWhatsApp(
                      message:
                          'Assalam o Alaikum! I need Umrah visa assistance.'),
                  style: FilledButton.styleFrom(
                      backgroundColor: BrandColors.whatsappGreen),
                  icon: const Icon(Icons.chat),
                  label: const Text('Start My Visa on WhatsApp'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}
