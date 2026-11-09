/// Homepage trust badges — the five authorisations the owner ordered
/// onto the end of the homepage (2026-11-10, design image
/// `image-14.png`: five white cards, logo on top, bold name, short
/// grey description).
///
/// The five name/description pairs are the owner's wording VERBATIM —
/// do not rephrase them. No licence or registration number appears
/// anywhere in this section (owner: licence numbers are NOT published;
/// see also `lib/core/constants/credentials.dart`, whose fields stay
/// empty until the owner supplies a real number).
///
/// Logos — resolved in the order the brief requires:
///  • IATA — cropped from the owner's design image (the official
///    stacked globe-and-wings mark; no usable SVG exists on Commons).
///  • SECP — Wikimedia Commons `SECP_logo_new.png` (315×316), whose
///    stated source is SECP's official website (secp.gov.pk).
///  • DTS — cropped from the owner's design image (the circular green
///    Department of Tourist Services seal; the DTS site's own header
///    mark is a plain "DTS" text logo and is wrong for this card).
///  • Serene Air PSA — the repo's bundled airline mark
///    `assets/airlines/er.png` (64×64, the same bird mark as the
///    reference card).
///  • PIA PSA — the repo's bundled airline mark
///    `assets/airlines/pk.png` (64×64, the same Urdu-calligraphy mark
///    as the reference card).
///
/// All five logos are bundled assets — nothing is hotlinked. Each logo
/// renders at 64px tall (native size or downscaled, never upscaled),
/// so every mark stays sharp.
library;

import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';

class TrustBadgesSection extends StatelessWidget {
  const TrustBadgesSection({super.key});

  /// Owner's wording, verbatim. The Serene Air PSA and PIA PSA cards
  /// were confirmed by the owner a second time ("ye rehne do" /
  /// "ye bhi rehne do") — do not reword, shorten, or alter any of
  /// these five in any way.
  static const _badges = [
    (
      asset: 'assets/images/trust/iata.png',
      label: 'IATA logo',
      name: 'IATA',
      body:
          'Officially authorized by IATA for reliable and trusted travel services',
    ),
    (
      asset: 'assets/images/trust/secp.png',
      label: 'SECP logo',
      name: 'SECP',
      body:
          'Authorized by SECP Security & Exchange Commission of Pakistan.',
    ),
    (
      asset: 'assets/images/trust/dts.png',
      label: 'DTS logo',
      name: 'DTS',
      body: 'Authorized by DTS Department of Tourist Services.',
    ),
    (
      asset: 'assets/airlines/er.png',
      label: 'Serene Air logo',
      name: 'Serene Air PSA',
      body: 'Authorized by Serene Air PSA for seamless travel services.',
    ),
    (
      asset: 'assets/airlines/pk.png',
      label: 'PIA logo',
      name: 'PIA PSA',
      body: 'Authorized by PIA PSA Pakistan International Airlines',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SectionHeader(
            eyebrow: 'OUR AUTHORIZATIONS',
            title: 'Authorized to serve you',
            subtitle: 'MavensFLY is authorized by these organizations.',
            center: true,
          ),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(
            builder: (context, constraints) {
              // Five across on desktop (the reference layout), two
              // across on tablet, one stacked column on phones.
              final columns = constraints.maxWidth >= 1024
                  ? 5
                  : constraints.maxWidth >= 700
                      ? 2
                      : 1;
              final width =
                  ((constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                          columns)
                      .clamp(0.0, double.infinity);
              return Wrap(
                spacing: AppSpace.lg,
                runSpacing: AppSpace.lg,
                children: [
                  for (final badge in _badges)
                    SizedBox(
                      width: width,
                      child: _TrustBadgeCard(badge: badge),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TrustBadgeCard extends StatelessWidget {
  const _TrustBadgeCard({required this.badge});

  final ({String asset, String label, String name, String body}) badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
        // E1 resting elevation: the border does the work; the shadow
        // is a soft lift only, as in the reference cards.
        boxShadow: const [
          BoxShadow(
            color: Color(0x140A1B33),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 64,
            child: Image.asset(
              badge.asset,
              height: 64,
              semanticLabel: badge.label,
              // A missing asset must never render as a broken-image
              // icon on a trust section: hold the space instead.
              errorBuilder: (context, error, stackTrace) =>
                  const SizedBox(height: 64),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          Text(
            badge.name,
            textAlign: TextAlign.center,
            style: AppType.h3(),
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            badge.body,
            textAlign: TextAlign.center,
            // Muted but AA-passing: textTertiary on white is 7.33:1.
            style: AppType.bodySmall(color: AppColors.textTertiary),
          ),
        ],
      ),
    );
  }
}
