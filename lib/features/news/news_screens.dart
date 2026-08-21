import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../data/models/cms_models.dart' show Post;
import '../../core/design/typography.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/cms_providers.dart';

final _dateFmt = DateFormat('d MMMM y');

/// /news — announcements & travel updates published from the admin panel.
class NewsListScreen extends ConsumerWidget {
  const NewsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posts = (ref.watch(postsProvider).value ?? const [])
        .where((p) => p.enabled)
        .toList(growable: false);
    return Column(
      children: [
        const PageHeader(
          eyebrow: 'MavensFly desk',
          title: 'News & Announcements',
          subtitle:
              'Visa policy updates, seasonal offers and travel advisories',
        ),
        const SizedBox(height: 48),
        ContentContainer(
          maxWidth: 860,
          child: posts.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(AppSpace.xl),
                  child: Text(
                      'No announcements yet — follow our WhatsApp and '
                      'socials for updates.',
                      style: AppType.body()),
                )
              : Column(children: [
                  for (final p in posts)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpace.md),
                      child: HoverLift(
                        goldBorderOnHover: true,
                        onTap: () => context.go('/news/${p.slug}'),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.lg),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        p.publishedAt == null
                                            ? ''
                                            : _dateFmt
                                                .format(p.publishedAt!)
                                                .toUpperCase(),
                                        style: AppType.eyebrow(
                                                color:
                                                    AppColors.gold600)
                                            .copyWith(
                                                fontSize: 10,
                                                letterSpacing: 1.6)),
                                    const SizedBox(height: 6),
                                    Text(p.title, style: AppType.h3()),
                                    const SizedBox(height: 6),
                                    Text(p.body,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppType.bodySmall()),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpace.md),
                              const Icon(Icons.arrow_forward,
                                  color: AppColors.gold600, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ),
                ]),
        ),
        const SizedBox(height: 64),
      ],
    );
  }
}

class NewsDetailScreen extends ConsumerWidget {
  const NewsDetailScreen({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The path segment may be a SLUG (what the site publishes and what
    // is prerendered) or a raw document ID (what every link written
    // before slugs existed carries, including ones already shared on
    // WhatsApp). Both resolve, and they will keep doing so: an id in a
    // customer's chat history is not something to break for tidiness.
    final posts = ref.watch(postsProvider).value ?? const <Post>[];
    final post = posts.where((p) => p.slug == postId).firstOrNull ??
        posts.where((p) => p.id == postId).firstOrNull;
    if (post == null) {
      return const Padding(
        padding: EdgeInsets.all(64),
        child: Center(child: Text('Post not found.')),
      );
    }
    return Column(
      children: [
        PageHeader(
          eyebrow: post.publishedAt == null
              ? 'Announcement'
              : _dateFmt.format(post.publishedAt!),
          title: post.title,
          subtitle: '',
        ),
        const SizedBox(height: 40),
        ContentContainer(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (post.imageUrl != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  child: SizedBox(
                      height: 320,
                      width: double.infinity,
                      child: SmartImage(url: post.imageUrl!)),
                ),
                const SizedBox(height: AppSpace.lg),
              ],
              for (final para in post.body.split('\n\n'))
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.md),
                  child: Text(para, style: AppType.body()),
                ),
            ],
          ),
        ),
        const SizedBox(height: 64),
      ],
    );
  }
}
