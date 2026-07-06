import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../features/admin/admin_providers.dart' show brandingProvider;
import '../design/tokens.dart';

/// The official MavensFly logo lockup.
///
/// The image asset carries only the wordmark + plane; the "TRAVEL AND
/// TOURS" line is rendered as real text so it stays razor-sharp and
/// readable at every size and on every background (gold on dark).
///
/// Admin override: settings/branding.logoData (base64 data URI) replaces
/// the wordmark image; the subtitle text remains.
class BrandLogo extends ConsumerWidget {
  const BrandLogo({super.key, this.height = 44, this.onDark = false});

  final double height;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branding = ref.watch(brandingProvider).value;
    final logoData = branding?['logoData'] as String?;

    final imageHeight = height * 0.68;
    final subtitleSize = (height * 0.14).clamp(7.5, 13.0);

    Widget image;
    if (logoData != null && logoData.startsWith('data:')) {
      final base64Part = logoData.substring(logoData.indexOf(',') + 1);
      image = Image.memory(
        base64Decode(base64Part),
        height: imageHeight,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) => _asset(imageHeight),
      );
    } else {
      image = _asset(imageHeight);
    }

    if (onDark) {
      image = ColorFiltered(
        colorFilter:
            const ColorFilter.mode(Colors.white, BlendMode.srcIn),
        child: image,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        image,
        SizedBox(height: height * 0.06),
        Text(
          'TRAVEL AND TOURS',
          style: GoogleFonts.montserrat(
            fontSize: subtitleSize,
            fontWeight: FontWeight.w700,
            letterSpacing: subtitleSize * 0.40,
            // Matches the original lockup: white on dark, navy on light.
            color: onDark ? Colors.white : AppColors.textPrimary,
            shadows: onDark
                ? [
                    Shadow(
                        color:
                            AppColors.ink950.withValues(alpha: 0.8),
                        blurRadius: 6),
                  ]
                : null,
          ),
        ),
      ],
    );
  }

  Image _asset(double h) => Image.asset(
        'assets/images/logo.png',
        height: h,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      );
}
