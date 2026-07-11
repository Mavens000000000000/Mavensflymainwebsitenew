import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/models/cms_models.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'hover_lift.dart';
import 'video_embed_stub.dart'
    if (dart.library.js_interop) 'video_embed_web.dart';

/// Premium testimonial card: text quote, optional customer photo or
/// review screenshot (tap → lightbox) and optional video testimonial
/// (play → inline player dialog). Media is admin-uploaded per review.
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review, this.showStars = true});

  final Review review;
  final bool showStars;

  static Uint8List? _decode(String? dataUri) {
    if (dataUri == null || !dataUri.contains(',')) return null;
    try {
      return base64Decode(dataUri.split(',').last);
    } catch (_) {
      return null;
    }
  }

  void _showLightbox(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(AppSpace.lg),
        child: GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          child: InteractiveViewer(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  void _showVideo(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: AppColors.ink950,
        insetPadding: const EdgeInsets.all(AppSpace.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: 'Close',
                ),
              ),
              AspectRatio(aspectRatio: 16 / 9, child: buildVideoEmbed(url)),
              const SizedBox(height: AppSpace.sm),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _decode(review.imageData);
    final videoUrl = review.videoUrl;
    final hasVideo = videoUrl != null && videoUrl.trim().isNotEmpty;
    return HoverLift(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bytes != null)
            InkWell(
              onTap: () => _showLightbox(context, bytes),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(AppRadius.lg)),
                    child: Image.memory(bytes,
                        height: 160,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        gaplessPlayback: true),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.ink950.withValues(alpha: .55),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.zoom_out_map,
                          size: 14, color: Colors.white),
                    ),
                  ),
                ],
              ),
            )
          else if (hasVideo)
            InkWell(
              onTap: () => _showVideo(context, videoUrl),
              child: Container(
                height: 150,
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: AppColors.inkGradient,
                  borderRadius: BorderRadius.vertical(
                      top: Radius.circular(AppRadius.lg)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.goldGradient,
                        boxShadow: AppShadows.goldGlow,
                      ),
                      child: const Icon(Icons.play_arrow,
                          size: 30, color: Colors.white),
                    ),
                    const SizedBox(height: 10),
                    Text('WATCH VIDEO TESTIMONIAL',
                        style: AppType.eyebrow(color: AppColors.gold300)
                            .copyWith(fontSize: 10, letterSpacing: 2)),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg + 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showStars) ...[
                  Row(children: [
                    for (var i = 0; i < 5; i++)
                      Icon(
                          i < review.stars
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: AppColors.gold500,
                          size: 18),
                    if (bytes != null && hasVideo) ...[
                      const Spacer(),
                      IconButton(
                        onPressed: () => _showVideo(context, videoUrl),
                        tooltip: 'Watch video',
                        icon: const Icon(Icons.play_circle_outline,
                            color: AppColors.gold600, size: 22),
                      ),
                    ],
                  ]),
                  const SizedBox(height: AppSpace.md),
                ],
                Text(review.quote,
                    style:
                        AppType.body().copyWith(fontStyle: FontStyle.italic)),
                const SizedBox(height: AppSpace.lg),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: AppColors.ink100,
                      child: Text(
                          review.name.isEmpty ? '•' : review.name[0],
                          style: AppType.h3(color: AppColors.ink800)
                              .copyWith(fontSize: 14)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(review.name,
                              style: AppType.h3().copyWith(fontSize: 14)),
                          Text(review.detail,
                              style: AppType.bodySmall(
                                      color: AppColors.textTertiary)
                                  .copyWith(fontSize: 12)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Reviews are collected from real bookings and
                    // published by staff — say so at a glance.
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.ink50,
                        borderRadius:
                            BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: AppColors.ink100),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.verified,
                              size: 12, color: AppColors.ink500),
                          const SizedBox(width: 4),
                          Text('VERIFIED',
                              style: AppType.eyebrow(
                                      color: AppColors.ink500)
                                  .copyWith(
                                      fontSize: 8.5,
                                      letterSpacing: 1.1)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
