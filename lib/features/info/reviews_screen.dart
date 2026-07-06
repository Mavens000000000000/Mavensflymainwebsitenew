import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';

class ReviewsScreen extends StatelessWidget {
  const ReviewsScreen({super.key});

  // Placeholder reviews — replaced by a Firestore `reviews` collection
  // managed from the admin panel.
  static const _reviews = [
    (
      'From visa to Ziyarat, everything was arranged perfectly. We only '
          'had to focus on our ibadah.',
      'Ahmed R.',
      'Executive Umrah — Lahore',
      5
    ),
    (
      'The Baku trip exceeded every expectation. Smooth itinerary, '
          'excellent hotels, zero stress.',
      'Fatima S.',
      'Baku Tour — Karachi',
      5
    ),
    (
      'Their travel assistant answered us at 2 AM when our flight '
          'changed. That is service you remember.',
      'Usman K.',
      'Economy Umrah — Islamabad',
      5
    ),
    (
      'My parents performed Umrah with them — wheelchair assistance at '
          'every airport, hotels right next to the Haram. JazakAllah.',
      'Hina M.',
      'VIP Umrah — Faisalabad',
      5
    ),
    (
      'Schengen file was prepared so thoroughly the embassy approved in '
          'twelve days. Worth every rupee.',
      'Bilal T.',
      'Visa Assistance — Rawalpindi',
      5
    ),
    (
      'Honest pricing. The quote on WhatsApp was the amount I paid — '
          'no surprises at any step.',
      'Sana A.',
      '4 Countries Tour — Multan',
      4
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          title: 'Traveler Reviews',
          subtitle: 'Real words from real journeys — and we\'re just '
              'getting started',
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
                final width = (constraints.maxWidth -
                        (columns - 1) * AppSpace.lg) /
                    columns;
                return Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.lg,
                  children: [
                    for (final (quote, name, detail, stars) in _reviews)
                      SizedBox(
                        width: width,
                        child: HoverLift(
                          child: Padding(
                            padding:
                                const EdgeInsets.all(AppSpace.lg + 4),
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    for (var i = 0; i < 5; i++)
                                      Icon(
                                        i < stars
                                            ? Icons.star
                                            : Icons.star_border,
                                        color: AppColors.gold500,
                                        size: 18,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: AppSpace.md),
                                Text(quote,
                                    style: AppType.body().copyWith(
                                        fontStyle: FontStyle.italic)),
                                const SizedBox(height: AppSpace.lg),
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 17,
                                      backgroundColor: AppColors.ink100,
                                      child: Text(name[0],
                                          style: AppType.h3(
                                                  color:
                                                      AppColors.ink800)
                                              .copyWith(fontSize: 14)),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(name,
                                              style: AppType.h3()
                                                  .copyWith(
                                                      fontSize: 14)),
                                          Text(detail,
                                              style: AppType.bodySmall(
                                                      color: AppColors
                                                          .textTertiary)
                                                  .copyWith(
                                                      fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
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
