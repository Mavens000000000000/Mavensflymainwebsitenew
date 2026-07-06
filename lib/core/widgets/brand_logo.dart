import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/admin/admin_providers.dart' show brandingProvider;

/// The official MavensFly logo — the original full lockup image, shown
/// exactly as-is. White-tinted on dark surfaces.
///
/// Admin override: settings/branding.logoData (base64 data URI) replaces
/// the bundled asset.
class BrandLogo extends ConsumerWidget {
  const BrandLogo({super.key, this.height = 44, this.onDark = false});

  final double height;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branding = ref.watch(brandingProvider).value;
    final logoData = branding?['logoData'] as String?;

    Widget image;
    if (logoData != null && logoData.startsWith('data:')) {
      final base64Part = logoData.substring(logoData.indexOf(',') + 1);
      image = Image.memory(
        base64Decode(base64Part),
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) => _asset(),
      );
    } else {
      image = _asset();
    }

    if (!onDark) return image;
    return ColorFiltered(
      colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
      child: image,
    );
  }

  Image _asset() => Image.asset(
        'assets/images/logo.png',
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      );
}
