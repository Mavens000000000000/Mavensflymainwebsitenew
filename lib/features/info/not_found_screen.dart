import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/focus_ring.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/responsive.dart';

/// Branded 404.
///
/// go_router's default error page renders the raw exception text
/// ("GoException: no routes for location: /x") on a bare white canvas —
/// no nav, no footer, no way back. A visitor who mistypes a URL or
/// follows a stale link should land somewhere that still looks like the
/// company and offers the next step, so this replaces it.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key, required this.location});

  /// The path that failed to match, echoed back so the visitor can see
  /// what was wrong with the link they followed.
  final String location;

  static const _links = [
    (Icons.mosque_outlined, 'Umrah packages', '/umrah-packages'),
    (Icons.travel_explore_outlined, 'International tours', '/tours'),
    (Icons.approval_outlined, 'Visa assistance', '/visas'),
    (Icons.public_outlined, 'Destination guides', '/destinations'),
    (Icons.help_outline, 'FAQs', '/faqs'),
    (Icons.call_outlined, 'Contact us', '/contact'),
  ];

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.section),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('404',
                style: AppType.display(color: AppColors.gold400)
                    .copyWith(fontSize: 72, height: 1)),
            const SizedBox(height: AppSpace.md),
            Semantics(
              headingLevel: 1,
              child: Text('We could not find that page',
                  style: AppType.h1(color: AppColors.textPrimary)),
            ),
            const SizedBox(height: AppSpace.sm + 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Text(
                'The link may be out of date, or the address may have a '
                'typo. Everything below is one tap away — or message the '
                'travel desk and we will point you straight to it.',
                style: AppType.body(color: AppColors.textSecondary),
              ),
            ),
            if (location.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.mist,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppColors.line),
                ),
                child: Text(location,
                    style: AppType.bodySmall(color: AppColors.textTertiary)
                        .copyWith(fontSize: 12.5)),
              ),
            ],
            const SizedBox(height: AppSpace.xl),
            GoldButton(
              label: 'Back to the homepage',
              icon: Icons.home_outlined,
              onPressed: () => context.go('/'),
            ),
            const SizedBox(height: AppSpace.xl + 8),
            Text('POPULAR PAGES',
                style: AppType.eyebrow(color: AppColors.gold600)
                    .copyWith(fontSize: 11, letterSpacing: 2.4)),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.md,
              children: [
                for (final (icon, label, route) in _links)
                  Semantics(
                    button: true,
                    label: label,
                    child: FocusRing(
                      child: InkWell(
                      onTap: () => context.go(route),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: Container(
                        constraints:
                            const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon,
                                size: 17, color: AppColors.gold700),
                            const SizedBox(width: 8),
                            Text(label,
                                style: AppType.button().copyWith(
                                    fontSize: 13,
                                    color: AppColors.ink700)),
                          ],
                        ),
                      ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
