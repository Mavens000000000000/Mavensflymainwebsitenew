import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/review_card.dart';
import '../../data/cms_providers.dart';
import '../../data/models/cms_models.dart';

class ReviewsScreen extends ConsumerWidget {
  const ReviewsScreen({super.key});

  // Built-in reviews shown until the admin publishes their own — supports
  // text, customer photos/screenshots and video testimonials per review.
  static const _builtin = [
    Review(
      quote: 'From visa to Ziyarat, everything was arranged perfectly. We '
          'only had to focus on our ibadah.',
      name: 'Ahmed R.',
      detail: 'Executive Umrah — Lahore',
    ),
    Review(
      quote: 'The Baku trip exceeded every expectation. Smooth itinerary, '
          'excellent hotels, zero stress.',
      name: 'Fatima S.',
      detail: 'Baku Tour — Karachi',
    ),
    Review(
      quote: 'Their travel assistant answered us at 2 AM when our flight '
          'changed. That is service you remember.',
      name: 'Usman K.',
      detail: 'Economy Umrah — Islamabad',
    ),
    Review(
      quote: 'My parents performed Umrah with them — wheelchair assistance '
          'at every airport, hotels right next to the Haram. JazakAllah.',
      name: 'Hina M.',
      detail: 'VIP Umrah — Faisalabad',
    ),
    Review(
      quote: 'Schengen file was prepared so thoroughly the embassy approved '
          'in twelve days. Worth every rupee.',
      name: 'Bilal T.',
      detail: 'Visa Assistance — Rawalpindi',
    ),
    Review(
      quote: 'Honest pricing. The quote on WhatsApp was the amount I paid — '
          'no surprises at any step.',
      name: 'Sana A.',
      detail: '4 Countries Tour — Multan',
      stars: 4,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cms = (ref.watch(reviewsProvider).value ?? const <Review>[])
        .where((r) => r.enabled)
        .toList(growable: false);
    final reviews = cms.isNotEmpty ? cms : _builtin;
    return Column(
      children: [
        const PageHeader(
          title: 'Traveler Reviews',
          subtitle: 'Real words, photos and videos from real journeys',
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Column(
            children: [
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 1024
                    ? 3
                    : constraints.maxWidth >= 680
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
                    for (final r in reviews)
                      SizedBox(
                          width: width, child: ReviewCard(review: r)),
                  ],
                );
              }),
              const SizedBox(height: AppSpace.xl),
              Text('Traveled with us? We\'d love your words.',
                  style: AppType.h3()),
              const SizedBox(height: AppSpace.md),
              GoldButton(
                label: 'Share Your Review',
                icon: Icons.rate_review_outlined,
                onPressed: () => openWhatsApp(
                    message:
                        'Assalam o Alaikum! I traveled with MavensFly and '
                        'want to share my review: '),
              ),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}
