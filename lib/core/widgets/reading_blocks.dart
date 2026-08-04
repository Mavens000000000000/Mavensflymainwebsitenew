import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'reveal.dart';

/// Premium long-form reading blocks shared by guides, destination pages
/// and policy/info pages: composed white panels with a gradient accent
/// rail instead of bare heading+paragraph runs.

class ReadingSection extends StatelessWidget {
  const ReadingSection({
    super.key,
    required this.heading,
    required this.body,
    this.index,
  });

  final String heading;
  final String body;

  /// Optional 1-based section number shown as a small eyebrow.
  final int? index;

  @override
  Widget build(BuildContext context) {
    return Reveal(
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: AppSpace.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.ink200, width: 1.2),
          boxShadow: AppShadows.rest,
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Gradient accent rail.
              Container(
                width: 4,
                decoration:
                    const BoxDecoration(gradient: AppColors.goldGradient),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.lg + 4,
                      AppSpace.lg, AppSpace.lg + 4, AppSpace.lg + 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (index != null) ...[
                        Text(
                            'SECTION ${index.toString().padLeft(2, '0')}',
                            style: AppType.eyebrow(
                                    color: AppColors.gold600)
                                .copyWith(
                                    fontSize: 9.5, letterSpacing: 2)),
                        const SizedBox(height: 6),
                      ],
                      // Styled as h2 but, until this, not announced as
                      // one — so a long guide was a single wall of text
                      // with no structure to jump through.
                      Semantics(
                        headingLevel: 2,
                        child: Text(heading,
                            style: AppType.h2().copyWith(fontSize: 21)),
                      ),
                      const SizedBox(height: AppSpace.sm + 2),
                      Text(body,
                          style: AppType.body().copyWith(height: 1.75)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Check-marked highlight pill used for destination highlights and
/// feature lists.
class HighlightTile extends StatelessWidget {
  const HighlightTile({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.sm + 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 1),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.goldGradient,
            ),
            child: const Icon(Icons.check, size: 13, color: Colors.white),
          ),
          const SizedBox(width: AppSpace.sm + 2),
          Expanded(
            child: Text(text,
                style: AppType.body().copyWith(fontSize: 14.5)),
          ),
        ],
      ),
    );
  }
}

/// Dark closing CTA panel for the end of long-form pages.
class ReadingCta extends StatelessWidget {
  const ReadingCta({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Reveal(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.xl),
        decoration: BoxDecoration(
          gradient: AppColors.inkGradient,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
              color: AppColors.gold400.withValues(alpha: .35)),
          boxShadow: AppShadows.rest,
        ),
        child: Column(
          children: [
            Text(title,
                textAlign: TextAlign.center,
                style: AppType.h2(color: Colors.white)
                    .copyWith(fontSize: 22)),
            const SizedBox(height: AppSpace.md),
            child,
          ],
        ),
      ),
    );
  }
}
