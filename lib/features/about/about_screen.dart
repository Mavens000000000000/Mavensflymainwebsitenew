import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          title: 'About MavensFly',
          subtitle: AppConstants.tagline,
          imageUrl: BrandImages.bannerSheikhZayed,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Who we are',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: BrandColors.navy),
              ),
              const SizedBox(height: 12),
              const Text(
                '${AppConstants.companyLegalName} is a Pakistani travel company '
                'specializing in Umrah packages, international tours and visa '
                'assistance. We believe every journey — especially a sacred one — '
                'deserves careful planning, honest pricing and a helping hand '
                'that never sleeps.\n\n'
                'From your first inquiry to your safe return home, our team '
                'handles visas, flights, hotels and transport so you can focus '
                'on what matters: the journey itself.',
                style: TextStyle(height: 1.7, fontSize: 15),
              ),
              const SizedBox(height: 32),
              Card(
                color: BrandColors.navy,
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Are you a travel agent?',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Join the MavensFly B2B Partner Program for wholesale '
                        'rates and dedicated agent support.',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85)),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () =>
                            openExternal(AppConstants.b2bPortalUrl),
                        style: FilledButton.styleFrom(
                            backgroundColor: BrandColors.gold,
                            foregroundColor: BrandColors.navyDark),
                        child: const Text('Visit Partner Portal'),
                      ),
                    ],
                  ),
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
